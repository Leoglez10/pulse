# Publication and citation plan

**Local draft. No live site, archived release or DOI is asserted.** Keep one authoritative copy. Git identifies the experiment revision, GitHub Pages presents the latest manuscript, and Zenodo preserves a frozen research edition.

## Reading edition · GitHub Pages

After the owner approves publication, select the published branch and `/docs` in [Pages settings](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site). The [entry point](index.md) is Markdown. Verify the resulting project URL, internal links and downloadable datasets from a signed-out browser. Until then, read the same files in Git. Do not place private notes or credentials under the publishing root.

## Archival edition · Zenodo

1. Freeze a research revision distinct from routine app releases. Review author names, order, affiliations, attribution, rights and explicit licenses for software, data and text. Do not assume a public repository grants a reuse license.
2. Record the full Git revision, study IDs, toolchain identity, protocol deviations and reproduction commands. Include source, raw data, failures, environment, report and checksums; verify in a clean checkout.
3. Prefer a [manual Zenodo deposit](https://help.zenodo.org/docs/deposit/create-new-upload/) per reviewed study. The [GitHub integration](https://docs.github.com/en/repositories/archiving-a-github-repository/referencing-and-citing-content) can archive every release; avoid coupling frequent application builds to scientific editions.
4. Preview metadata with the owner. Publish only on separate approval. Verify the record and files, then link the version DOI and exact Git revision back here. Use that edition's DOI for a reported result. Keep earlier studies intact when correcting data.

No fabricated authors, placeholder DOI, public access token or unpublished citation should appear in the paper.
