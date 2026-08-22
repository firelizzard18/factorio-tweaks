# Contributing

Read the notes before changing anything.

- [docs/dev-notes.md](docs/dev-notes.md) — engine facts this mod depends on,
  known rough edges, TODOs.
- [docs/maglev.md](docs/maglev.md) — the maglev design. Read this in full before
  touching anything under maglev.

Most of what looks arbitrary isn't. Prototype names carry an `ethan-` prefix that
can't be renamed without invalidating saves; the collectors park a million tiles
from anything for a reason; the fuel transfer is additive, one quantum at a time,
for a reason; the energy ball and the item that actually burns are separate
prototypes for a reason. The docs say which reason. Alternatives that look
obviously better were usually tried or worked out and rejected, and the rejection
is written down too.

If you change something the notes describe, update the notes in the same change.
