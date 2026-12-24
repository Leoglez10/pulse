import { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { patches } from './patches.js';

// Identifies this document. A navigation or a reload would change it.
const nonce = [...crypto.getRandomValues(new Uint8Array(8))].map((byte) => byte.toString(16).padStart(2, '0')).join('');

const invoke = (command, args) => window.webkit.messageHandlers.pulse.postMessage({ command, args });

function App() {
  const [count, setCount] = useState(0);
  const [name, setName] = useState('Leo');
  const [greeting, setGreeting] = useState('');
  const [problem, setProblem] = useState('Waiting for the backend');
  const latest = useRef(0);
  const current = useRef(name);
  current.current = name;

  async function greet() {
    const call = ++latest.current;
    try {
      const value = await invoke('greet', { name: current.current });
      if (call !== latest.current) return;
      setGreeting(value);
      setProblem('');
    } catch (error) {
      if (call === latest.current) setProblem(error.message);
    }
  }

  useEffect(() => {
    greet();
    window.addEventListener('pulse:revision', greet);
    return () => window.removeEventListener('pulse:revision', greet);
  }, []);

  return (
    <main data-nonce={nonce}>
      <svg id="patches" width="40" height="20" aria-hidden="true">
        {greeting && patches(greeting).map((color, index) => (
          <rect key={index} x={index * 20} width="20" height="20" fill={`rgb(${color})`} />
        ))}
      </svg>
      <h1 id="greeting" aria-live="polite">{greeting}</h1>
      <p id="problem" role="status">{problem}</p>
      <form onSubmit={(event) => { event.preventDefault(); greet(); }}>
        <label>Name <input id="name" value={name} onChange={(event) => setName(event.target.value)} /></label>
        <button>Greet</button>
      </form>
      <label>Draft <textarea id="draft" rows="4" /></label>
      <button id="count" type="button" onClick={() => setCount((value) => value + 1)}>Count: {count}</button>
    </main>
  );
}

createRoot(document.getElementById('root')).render(<App />);
