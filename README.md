# Domain Zero Directory -- Pipeline

![banner](banner.jpeg)

**Difficulty: God tier (final capstone).** The eighth and final box of
**Domain Zero Directory**, a new 8-tier red-team game -- a separate
ladder from [The Halcyon Protocol](https://github.com/A3lxq?tab=repositories&q=synnefo-)
series. The "ultimate domain compromise becomes infrastructure
compromise" finale.

This box: a stale onboarding credential leaked via a guest SMB share
unlocks a CI/CD pipeline dashboard (a plain LDAP-simple-bind login
against the real nested AD DC, over LDAPS). The dashboard's
"nightly-build" job has a real, unsanitized "target" parameter --
classic CI/CD argument injection, not weakened for this box -- giving
RCE on a separate runner container that has `/var/run/docker.sock`
mounted into it. That RCE is used to spin up a brand-new throwaway
container reaching a named volume nothing else has mounted -- the
real container-escape step. 10 real flags, no decoys.

Reuses this game's own
[legendary-ferrymans-relay](https://github.com/A3lxq/legendary-ferrymans-relay)-equivalent
nested-Docker isolation pattern from The Halcyon Protocol series: the
entire 3-service stack (ad-dc, ci-app, ci-runner) runs inside one
disposable Docker daemon per team instance, so the docker.sock
escalation lands in that one team's own throwaway daemon, never the
real shared orchestrator host. ad-dc and ci-runner are both
internal-only -- ci-app (the published front door) runs sshd with a
fixed, discoverable debug-shell account as the only network path onto
them.

A deliberate scoping note, stated plainly: the original design brief
for this box ("domain-admin creds unlock a CI/CD runner") is
reinterpreted here as a leaked low-privilege AD credential, not
literal domain-admin -- this box is a fully self-contained per-team
instance with no prior "already-compromised" state from another box,
and this game's own Legendary tier already owns the real
ACL-abuse-to-domain-admin mechanic.

> "GHOST-0 was never closed. Whoever opened that ticket thought it was
> one account. It wasn't." — see [`STORY.md`](STORY.md) for the full
> case file.

## Running it

This box is built and provisioned per-team by
[ctf-orchestrator](https://github.com/A3lxq/CTF-orchestrator) (Docker
backend only -- same as legendary-ferrymans-relay, since this box's
own design needs real Docker-socket access as part of the puzzle) --
this repo holds the box's own source
(`docker/{ad-dc,ci-app,ci-runner}/`, the per-team `CTF_SECRET`/HMAC
flag scheme) which the orchestrator pulls in as a git submodule under
its own `boxes-src/domainzero-god-pipeline/`.

To build the 3 images standalone for testing (the full stack needs
the orchestrator's own nested-Docker bring-up to actually run --
see `ctf-orchestrator/orchestrator/backends/nested_stacks/domainzero_god_pipeline.py`):
```bash
docker build -f docker/ad-dc/Dockerfile -t ctf-boxes/domainzero-god-pipeline-ad-dc:latest .
docker build -f docker/ci-app/Dockerfile -t ctf-boxes/domainzero-god-pipeline-ci-app:latest .
docker build -f docker/ci-runner/Dockerfile -t ctf-boxes/domainzero-god-pipeline-ci-runner:latest .
```

## More

- [`STORY.md`](STORY.md) — the in-universe case file
