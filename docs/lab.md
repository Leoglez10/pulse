# Phase 0 lab notebook · macOS arm64

These are **throwaway inputs**, not a starter app. Use a fresh scratch directory with the [recorded tools](research.md). Do not run in an existing project. Copy each named block to its indicated relative path; replace the generated probe files. Run shell blocks in order from the scratch root. No dependency downloads required. Keep Python assertions enabled.

```sh
work=$(mktemp -d)
cd "$work" || exit 1
export TMPDIR="$work/" BLOOD_DAEMON=0 CLANG_MODULE_CACHE_PATH="$work/clang"
blood new probe
mkdir abi native codec
```

## E1 · One tiny worker

**`probe/package.blood`**

```blood
Package {
    name: "probe"
    version: "0.1.0"
    entry: "probe.main"
}
```

**`probe/main.blood`**

```blood
namespace probe

pub fn greet(name: str) -> str {
    "Hello, $name"
}

pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError } {
    let b = std.bytes.Bytes.new()
    while std.sys.Stdio.read_in(mut b)? > 0 {
        let name = b.to_str() catch { std.Malformed { .. } => "invalid" }
        std.sys.Stdio.write_out("${greet(name.trim())}\n")?
        b.clear()
    }
}

test "greets" {
    assert greet("Leo") == "Hello, Leo"
}
```

```sh
(cd probe && blood test && blood check && blood lint &&
 blood build --dev -o ../worker && blood map --sig probe.greet)
printf 'Leo\n' | ./worker
printf 'Leo\nAda\n' | ./worker
```

Observed one greeting for Leo. The second input produced two lines, **Hello, Leo** and **Ada** rather than two greetings. A pipe read is not a message. The timing probe below deliberately allows only a single short outstanding request per child. Do not reuse this reader for the application.

Negative control: in a separate copy of the two probe files, put `@command` on the line immediately before `pub fn greet` and run `blood check`. Observed exit 1 at the attribute. Restore clean inputs before measuring.

## E2 · Staged replacement

**`measure.py`**

```python
from pathlib import Path
import subprocess as sp
import time, select, statistics, math, os
source = Path("main.blood")
base = source.read_text()
def build():
    t = time.perf_counter_ns()
    sp.run(["blood","build","--dev","-o","../worker.next"],
           check=True, stdout=sp.PIPE, timeout=30)
    return (time.perf_counter_ns()-t)/1e6
def spawn():
    return sp.Popen(["../worker"],stdin=sp.PIPE,stdout=sp.PIPE)
def ask(p, tag, name):
    p.stdin.write((name+"\n").encode())
    p.stdin.flush()
    assert select.select([p.stdout],[],[],3)[0], "reply timeout"
    assert p.stdout.readline() == f"{tag}, {name}\n".encode()
def retire(p):
    p.stdin.close()
    assert p.wait(3)==0
    p.stdout.close()
def stats(row):
    return round(statistics.median(row),2),round(sorted(row)[math.ceil(len(row)*.95)-1],2)
print("prime",build())
warm = [round(build(),2) for i in range(20)]
print("warm",warm,stats(warm))
os.replace("../worker.next","../worker")
p=spawn()
tag="Hello"
rows=[]
try:
    ask(p,tag,"Leo")
    for i in range(20):
        new=f"Hi{i:03}"
        source.write_text(base.replace("Hello",new))
        t=time.perf_counter_ns()
        ms=build()
        os.replace("../worker.next","../worker")
        q=spawn()
        ask(q,new,"Léo")
        elapsed=(time.perf_counter_ns()-t)/1e6
        ask(p,tag,"Leo")
        retire(p)
        p,tag=q,new
        rows.append((round(ms,2),round(elapsed,2)))
    print("rows",rows)
    print("build,reply",*[stats(col) for col in zip(*rows)])
finally:
    retire(p)
    source.write_text(base)
```

```sh
(cd probe && python3 -u ../measure.py)
```

Compare to [observed rows](phase-0.csv). The no-edit series runs first; only the last two columns are paired. Each edit changes an equal-length literal and the matching expectation, not the signature. The loop builds, not tests, each variant. It checks the old child **after** the new one responds, then closes the old input and waits for a clean exit. The path is replaced *before* health checking; no rollback is implemented here. A failed run invalidates the series. This is neither a supervisor nor a safe deployment recipe.

## E3 · C ABI exports and host languages

**`abi/package.blood`**

```blood
Package {
    name: "probeabi"
    ffi: Ffi { symbols: ["pulse_add"] }
}
```

**`abi/add.blood`**

```blood
namespace probeabi

@export("pulse_add")
pub fn add(a: i32, b: i32) -> i32 {
    a + b
}

test "adds" {
    assert add(20, 22) == 42
}
```

**`caller.c`**

```c
#include "probe.h"
#include <stdio.h>
int main(void) {
    int n = pulse_add(20,22);
    int trap = blood_last_trap_code();
    printf("%d trap=%d\n", n, trap);
    return n != 42 || trap != 0;
}
```

**`caller.swift`**

```swift
let value = pulse_add(20, 22)
let trap = blood_last_trap_code()
print(value, trap)
precondition(value == 42 && trap == 0)
```

```sh
(cd abi && blood test && blood check && blood lint &&
 blood build probeabi --emit cdylib --emit-header ../probe.h -o ../libprobe.dylib &&
 blood build probeabi --emit staticlib -o ../libprobe.a)
clang caller.c ./libprobe.a -o static && ./static
clang caller.c ./libprobe.dylib -Wl,-rpath,@executable_path -o dynamic && ./dynamic
otool -L dynamic
swiftc -module-cache-path "$work/swift-cache" -import-objc-header probe.h caller.swift libprobe.a -o swift-test && ./swift-test
(cd probe && blood build probe.greet --dev --emit dylib -o ../reload.dylib &&
 blood build --dev --export-rt -o ../rt-host)
```

C returned 42 with trap 0 in both cases. The dynamic caller linked against `@rpath/libprobe.dylib`. Swift printed `42 0`. The last two commands tested emission only, **not** loading, unloading or state migration. For real embedding review the generated header, thread entry, ownership and trap contract for the exact compiler used.

## E4 · Blood imports a native symbol

**`native/package.blood`**

```blood
Package {
    name: "nativeprobe"
    entry: "nativeprobe.main"
    ffi: Ffi {
        symbols: ["has_webkit"]
        macos: Link {
            c_sources: ["bridge.m"]
            frameworks: ["Foundation", "WebKit"]
        }
    }
}
```

**`native/bridge.m`**

```objective-c
#import <WebKit/WebKit.h>
int has_webkit(void) {
    @autoreleasepool { return [WKWebView class] != Nil; }
}
```

**`native/main.blood`**

```blood
namespace nativeprobe

extern service Bridge {
    fn available() -> i32 = "has_webkit";
}

pub fn main() -> u8 {
    provide { Bridge } {
        if Bridge.available() == 1 { 0 } else { 1 }
    }
}

test "has WebKit" {
    provide { Bridge } {
        assert Bridge.available() == 1
    }
}
```

```sh
(cd native && blood test && blood check && blood lint &&
 blood build --dev -o ../native-test) && ./native-test
```

Observed exit 0. This looks up a class; it does not allocate a WebView or start AppKit.

## E5 · Negative schema test

**`codec/package.blood`**

```blood
Package { name: "codec" }
```

**`codec/codec.blood`**

```blood
namespace codec

@derive(std.Json)
pub struct Args {
    name: str
}

test "decodes a name" {
    let a: Args = std.json.decode("{\"name\":\"Leo\"}")?
    assert a.name == "Leo"
}

test "rejects an extra field" {
    let a: Result<Args, std.json.Bad> = try std.json.decode("{\"name\":\"Leo\",\"admin\":true}")
    assert a.is_err()
}

test "rejects a duplicate field" {
    let a: Result<Args, std.json.Bad> = try std.json.decode("{\"name\":\"Leo\",\"name\":\"Ada\"}")
    assert a.is_err()
}

test "rejects wrong type" {
    let a: Result<Args, std.json.Bad> = try std.json.decode("{\"name\":12}")
    assert a.is_err()
}
```

```sh
(cd codec && blood check && blood lint && blood test)
```

On 0.0.19 the final command **exited 1**: three assertions passed and the extra-field rejection failed. This is a probe of a proposed Pulse rule, not a claim that Blood violates its own spec. Recheck after compiler changes.
