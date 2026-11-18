# Plans

Design notes for DoodleBug, written before the code changed. Each file records the
problem, the decision, what was built, and how it was verified. They are meant to
be read together — later plans assume the earlier ones.

| Plan | Topic |
| --- | --- |
| [01-placement-ux.md](01-placement-ux.md) | Placing and re-placing the outline; no dead ends |
| [02-modes.md](02-modes.md) | Outline / Grayscale / Color and the detail slider |
| [03-minimal-hud.md](03-minimal-hud.md) | The smallest control set that still does the job |
| [04-theme-and-logo.md](04-theme-and-logo.md) | Royal blue + salmon + gold; the two-eyed mark |
| [05-local-ui-iteration.md](05-local-ui-iteration.md) | Iterating UI without the phone/signing loop |
| [06-paint-by-numbers.md](06-paint-by-numbers.md) | Feature chooser and on-device Paint by Numbers maps |
| [99-backlog.md](99-backlog.md) | Folders/projects/resume sketch and camera modes (not built yet) |

## Writing a new plan

1. Add `plans/NN-short-name.md` with **Problem**, **Decision**, **Implementation**,
   **Verification**, and **Open questions** sections.
2. Keep it short enough to read in one sitting; link to files instead of copying
   code.
3. When the work is done, add a `Status: done (date)` line at the top and update
   the table above.
