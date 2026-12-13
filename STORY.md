# Case File 8: Pipeline

Domain Admin on Meridian's real directory answers the technical
question. It doesn't answer the one that's been following this
engagement since Case File 1: why did a departed contractor's badge
still work eight months later, and why did the same pattern — a stale
account, a leftover permission, a credential nobody rotated — repeat
at every single tier?

The answer isn't in the domain. It's in the pipeline that provisions
accounts onto it. A guest SMB share — the same kind of oversight that
opened Case File 1 — leaks one more stale onboarding credential, this
time onto a CI/CD dashboard sitting in front of a nested, self-contained
copy of Meridian's AD. The dashboard's own build job takes a parameter
it never sanitizes; that's remote code execution on the runner behind
it, a runner that — like too much of Meridian's infrastructure — has
direct access to its own Docker daemon. From there, a throwaway
container reaching a volume nothing else was supposed to touch is the
last step: container escape, closing out the engagement on the same
floor it started on.

GHOST-0 was never one ghost account. It was this pipeline, quietly
re-creating the exact conditions for Case Files 1 through 7 every time
it ran, for as long as nobody looked. Case File 8 is the finding that
explains all the others — and the one Meridian actually needed.
