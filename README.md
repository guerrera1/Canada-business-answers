# Canada Business Answers

An interactive prototype based on a Figma design, built with the
[GC Design System](https://design-system.canada.ca/) web components.
Account details, messages, roadmaps and funding results are sample data; the
prototype cannot access or change government accounts.

The prototype has two products that share a top navigation bar so you can
switch between them:

- **Canada Business Answers** (`index.html`): the business chat assistant.
- **Dashboard** (`dashboard.html`): an admin dashboard with platform usage,
  regional search activity and agent coverage (sample data).

## View online

Hosted with GitHub Pages: https://guerrera1.github.io/Canada-business-answers/
(Dashboard: https://guerrera1.github.io/Canada-business-answers/dashboard.html)

The online version does not include the AI chat backend, so free-form chat
questions will show an error. The scripted example flows work.

## Run locally (with optional AI chat)

On Windows, clone this repository, open PowerShell in its folder, and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\server.ps1
```

Open http://localhost:8765/ in your browser (the Dashboard is at
http://localhost:8765/dashboard.html). GC Design System components load
from the official CDN, so an internet connection is required.

For optional OpenAI chat, follow the API key instructions in [RUN.txt](RUN.txt).
Do not commit or share API keys.