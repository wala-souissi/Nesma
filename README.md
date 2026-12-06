# Nesma

A low-cost, person-following harvest cart with on-cart weighing and automatic
digital harvest labels, designed for women agricultural workers in Tunisia.
Built for the **TSYP14 Women and Rural Agriculture Innovation Challenge**
(IEEE Tunisia). Primary track: Track 1, low technological automation.

## The problem
Women carry crates by hand along the rows, have no reliable record of what
they harvest, and sell through intermediaries who set the price. Nesma tackles
the three together: it **carries** the harvest, **weighs and records** every
load in the field (even offline), and turns the session into a **label** that
buyers can see and use to call the producer directly.

## How it works
1. The worker wears a coded IR tag. The cart follows her and stops safely.
2. She picks a vegetable button; each load is weighed once and added to a total.
3. FINISH closes the session and saves it to the microSD card.
4. When Wi-Fi is available, the session is sent as JSON to the app, which builds
   the harvest label (quantity, date, location, producer contact).

Two ESP32 boards keep motion and safety separate from weighing, storage and
Wi-Fi, so a network or SD problem can never delay a motor stop.

## Repository layout
| Path | Content |
|------|---------|
| `app/` | Worker/cooperative and buyer app (not started) |
| `docs/report/` | Phase 1 technical report (PDF) |
| `docs/hardware/` | Wiring diagrams |
| `docs/media/` | 3D simulation video |
| `docs/handoff.md` | Full project context, pinout, roadmap |
