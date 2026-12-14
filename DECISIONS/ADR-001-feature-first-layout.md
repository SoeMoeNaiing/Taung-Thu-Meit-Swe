# ADR-001: Feature-first folder layout
- Status: Accepted
- Context: Hackathon velocity and avoiding cross-feature coupling.
- Decision: Organize user-facing features under `lib/features/<feature>/` and shared primitives under `lib/core/`. Forbid feature-to-feature imports.
