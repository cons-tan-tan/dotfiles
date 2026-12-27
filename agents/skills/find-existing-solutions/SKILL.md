---
name: find-existing-solutions
description: Decide whether to reuse, adapt, or build a missing capability when the choice of dependency or implementation is open.
---

# Find existing solutions

Isolate the missing behavior, including tricky edge cases. Reuse prior findings. Check uncertain assumptions against the target versions, project interfaces, and declared dependencies. Treat a transitive, test-only, or machine-local package as a new dependency if the target would need to declare it.

Unless the user requested further research or comparison, stop searching when a standard feature, project code, or an existing dependency covers the need with reasonable integration effort. Keep small adapters and application policy local.

Limit external research to the unresolved question or requested comparison. Respect restrictions on external access and use generic search terms.

- To check a specific feature or version, consult its definition or official documentation directly.
- For OSS discovery and comparison, use the `mekiki` skill if available with a working CLI or MCP server. Otherwise consult the relevant registry and upstream sources directly. Distinguish failed checks from checks you couldn't run.

Compare actual behavior, integration and ongoing maintenance against the smallest viable local solution. Check compatibility, licensing and maintenance before recommending a new dependency. Stop when further research is unlikely to change the choice.

For a consequential choice, briefly give the deciding evidence and any unresolved limitation. If building, explain what ruled out reuse. Keep research proportional to the request and continue the requested work.
