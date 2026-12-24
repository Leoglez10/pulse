import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { base, github } from './scripts/content.mjs';

const planned = { text: 'Proposed', variant: 'note' };
const exploratory = { text: 'Exploratory', variant: 'caution' };

export default defineConfig({
  site: 'https://leoglez10.github.io',
  base,
  trailingSlash: 'always',
  integrations: [starlight({
    title: 'Pulse',
    description: 'Measuring the cost of changing a desktop application.',
    logo: { src: './src/assets/mark.svg' },
    social: [{ icon: 'github', label: 'GitHub', href: github }],
    customCss: ['./src/styles/pulse.css'],
    components: { Hero: './src/components/Home.astro', Pagination: './src/components/Pagination.astro' },
    expressiveCode: { shiki: { langAlias: { blood: 'rust', 'objective-c': 'c' } } },
    sidebar: [
      { label: 'Overview', items: [
        { label: 'Home', link: '/' },
        { slug: 'vision', label: 'Vision' },
        { slug: 'reproduce', label: 'Getting started' },
      ] },
      { label: 'Architecture', items: [
        { slug: 'architecture', label: 'Prototype design', badge: planned },
        { slug: 'decisions/0001-worker-boundary', label: 'ADR 0001 · Worker boundary', badge: planned },
        { slug: 'security', label: 'Security posture' },
        { slug: 'blood-feasibility', label: 'Blood internals' },
      ] },
      { label: 'Research', items: [
        { slug: 'manuscript', label: 'Manuscript' },
        { label: 'Hypotheses', link: '/manuscript/#3-questions-and-decisions' },
        { label: 'Methodology', link: '/manuscript/#e01-protocol-recorded-before-the-pilot' },
        { slug: 'research', label: 'Phase 0 findings', badge: exploratory },
        { slug: 'lab-notebook', label: 'Phase 0 notebook' },
        { label: 'Studies and editions', link: '/editions/' },
      ] },
      { label: 'Benchmarks', items: [
        { label: 'Benchmark lab', link: '/lab/', badge: exploratory },
        { slug: 'benchmark-protocol', label: 'Comparison protocol', badge: planned },
        { slug: 'competitors', label: 'Desktop ecosystem' },
      ] },
      { label: 'Project', items: [
        { slug: 'roadmap', label: 'Roadmap' },
        { slug: 'publication', label: 'Publications' },
      ] },
    ],
  })],
});
