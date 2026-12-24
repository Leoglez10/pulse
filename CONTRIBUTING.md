# Contributing to the feasibility study

Start with a falsifiable question. For example: *Does this compiler version reject unknown fields when decoding the exact E5 fixture?*

1. Read the [report](docs/research.md) and identify the relevant [lab input](docs/lab.md) or [milestone criterion](ROADMAP.md).
2. Run only trusted inputs in a fresh temporary directory. Record hardware, compiler hash, store vintage, SDK, commands, exit codes and expected versus actual output. Never include credentials or personal paths.
3. Keep old measurements intact. Add a dated result with raw observations and clearly label changes to the fixture or methodology. Separate evidence from recommendations.
4. For behavior changes, specify acceptance cases first, demonstrate the failure, make the smallest change and rerun the relevant checks. Check Markdown links and code examples for documentation changes.

Use English for repository material and Conventional Commits. Keep one reviewable concern per change. A design proposal does not authorize a release, external publication or dependency installation. Check [security guidance](SECURITY.md) before sharing failures.

The [compiler pilot](benchmarks/README.md) has an integration suite: `python3 -B -m unittest discover -s benchmarks`. No framework build exists yet.
