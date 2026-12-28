# Security Policy

## Supported Versions

Jido Studio is not yet published on Hex. It has two supported lines, each on
its own branch. A security fix lands on every affected branch.

| Line | Branch | For | Security fixes |
| --- | --- | --- | --- |
| Jido v3 rebuild | `main` | Jido 3.0 prereleases | Yes |
| Jido v2 Studio | `v2.x` | Jido 2.x | Yes |

Studio is installed from Git, so a fix ships as a new commit on the branch. To
get it, update the `ref` in your dependency to a commit that contains the fix.

The `v2.x` branch stays supported for the foreseeable future and has no
planned end date. If that changes, this file will give the end date.

Published security advisories identify the affected commits and the commit
that contains the fix.

See the list of
[published security advisories](https://github.com/agentjido/jido_studio/security/advisories).

## Report a Vulnerability

Report a suspected vulnerability with
[GitHub private vulnerability reporting](https://github.com/agentjido/jido_studio/security/advisories/new).

Do not report a vulnerability in a public issue, discussion, or pull request.

Include this information when possible:

- A clear description of the vulnerability
- The affected branch (`main`, `v2.x`, or both) and commit
- Reproduction steps or a proof of concept
- The affected files or functions
- The possible confidentiality, integrity, or availability impact
- Known workarounds or a proposed fix
- Whether you shared the information with another party
- Whether you want public credit

Do not include real API keys, access tokens, private prompts, or user data.

## What to Expect

We aim to acknowledge a report within two business days. We will assess its
scope and severity, keep the reporter informed of important changes, and
develop and test a fix in private.

We use coordinated vulnerability disclosure. We will agree on a public
disclosure date with the reporter and other coordinators. The date can depend
on severity, active exploitation, fix complexity, and downstream risk.

We can coordinate CVE assignment and publication with the Erlang Ecosystem
Foundation CVE Numbering Authority.

We will give public credit when the reporter requests it.

## Research Guidelines

Make a good-faith effort to:

- Avoid privacy violations
- Avoid service disruption or data destruction
- Access only the data that is necessary to demonstrate the vulnerability
- Keep vulnerability details private during the coordinated disclosure

We will not start legal action for good-faith security research that follows
this policy.

This project does not operate a bug bounty program or promise payment for
reports.
