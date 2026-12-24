# Publication and citation plan

**The [reading edition](https://leoglez10.github.io/pulse/) is live. No Zenodo record or DOI has been published.** Git identifies the experiment revision. Pages presents the latest manuscript. A future Zenodo deposit will preserve a frozen research edition.

## Reading edition · GitHub Pages

Each push to `main` builds the site in `site/` from the repository Markdown, including [the manuscript](index.md), and publishes it to GitHub Pages. The build fails on a broken internal link. After each deployment, check the public site, navigation and downloadable datasets without signing in. Keep private notes and credentials out of the repository.

## Archival edition · Zenodo

1. Freeze a research revision distinct from routine app releases. Review author names, order, affiliations, attribution, rights and explicit licenses for software, data and text. Do not assume a public repository grants a reuse license.
2. Record the full Git revision, study IDs, toolchain identity, protocol deviations and reproduction commands. Include source, raw data, failures, environment, report and checksums; verify in a clean checkout.
3. Prefer a [manual Zenodo deposit](https://help.zenodo.org/docs/deposit/create-new-upload/) per reviewed study. The [GitHub integration](https://docs.github.com/en/repositories/archiving-a-github-repository/referencing-and-citing-content) can archive every release; avoid coupling frequent application builds to scientific editions.
4. Preview metadata with the owner. Publish only on separate approval. Verify the record and files, then link the version DOI and exact Git revision back here. Use that edition's DOI for a reported result. Keep earlier studies intact when correcting data.

No fabricated authors, placeholder DOI, public access token or unpublished citation should appear in the paper.
