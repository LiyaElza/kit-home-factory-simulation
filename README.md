# Kit Home Factory Simulation Study

A full discrete-event simulation (DES) study of a manufacturing system,
including statistical model calibration from historical data, Monte Carlo
scenario analysis, and data-driven operational recommendations — built in Julia.

## Problem

A small Australian kit home manufacturer is struggling to meet rising demand.
The factory has two sequential processes — machining and assembling — with a
capacity constraint: the assembly shed holds at most 6 incomplete kit homes.
If the shed is full, machined units are blocked and cannot proceed.

Management proposed three improvements:
1. Reduce machining time to 60% of current rate
2. Reduce assembly time to 75% of current rate
3. Increase shed capacity from 6 to 10 units

**Goal:** determine which improvement maximises daily throughput, that is the ready for delivery outputs per day, using simulation.

## Workflow

### 1. Statistical Calibration from Historical Data (`src/analysis.jl`)
- Analysed factory records using Q-Q plots against four distribution
  families: Normal, Exponential, Pareto, Uniform
- Applied method of matching moments to estimate parameters
- Key insight: raw machining times included shed-blocking delays —
  these were identified and filtered before fitting

**Calibrated parameters:**

| Process | Distribution | Parameters |
|---|---|---|
| Inter-arrival | Pareto | α = 2.1034, β = 6.1096 |
| Machining | Normal | μ = 12.98hrs, σ² = 1.22 |
| Assembly | Exponential | θ = 16.78hrs |

### 2. Monte Carlo Simulation Harness (`src/harness.jl`)
- 200 independent seeds × 4 scenarios = 800 simulation runs
- Time horizon: 3,000 hours per run
- Parameters loaded from `parameters/scenarios.csv`
- Per-run output: entity CSV (timestamps per kit home) +
  state CSV (queue lengths over time)

### 3. Analysis
- **Ensemble averages** across seeds: daily flowthrough,
  machining/assembly waiting times, time-weighted queue lengths
- **Windowed averages** (50hr windows): queue dynamics over time,
  plotted as time-series for all scenarios

## Key Findings

| Scenario | Flowthrough (units/day) | Avg machining wait | Avg assembly wait |
|---|---|---|---|
| Base case | 1.857 | 416.3 hrs | 75.9 hrs |
| Reduce machining 60% | 1.876 | 371.7 hrs | 91.2 hrs |
| **Reduce assembly 75%** | **2.050** | **235.9 hrs** | **32.7 hrs** |
| Increase shed to 10 | 1.873 | 360.8 hrs | 127.7 hrs |

**Recommendation:** Only reducing assembly time (Scenario 2) improved
throughput and reduced waiting times across both services. See
`report/project_report.pdf` for full analysis and supporting plots.

## How to Run

**Requirements:** Julia 1.9+

Install dependencies:
```julia
using Pkg
Pkg.add(["CSV", "DataFrames", "DataStructures",
         "StableRNGs", "Distributions", "StatsPlots", "Dates"])
```

**Step 1 — Calibrate model from historical data:**
```bash
cd src
julia analysis.jl
```
Outputs Q-Q plots to `qqplots/` and a timestamped terminal log.

**Step 2 — Run simulation harness (4 scenarios × 200 seeds):**
```bash
cd src
julia harness.jl
```
**Step 3 — Quick single-run test:**
```bash
cd src
julia factory_run.jl
```

## Architecture

src/
├── factory_fns.jl     # Core DES engine: entities, events, state, update logic
├── factory_output.jl  # CSV writers and metadata logging
├── factory_run.jl     # Quick single-run test script
├── analysis.jl        # Historical data calibration and Q-Q plots
└── harness.jl         # Monte Carlo harness, ensemble & windowed averaging

data/
├── historical_kh_large.csv         # Historical entity-level data (full)
└── historical_factory_large.csv    # Historical state-level data (full)

parameters/
└── scenarios.csv      # Parameters for all 4 scenarios

report/
└── project_report.pdf # Full analysis report with findings

## System Design

The factory is modelled as a two-stage queue with blocking:

Orders → [Machining Queue] → Machining Server → [Assembly Queue (max 6)] → Assembly Server → RfD
↑
If full: block here

Key design features:
- **Priority event queue** for O(log n) event scheduling
- **Blocking logic** — machined units are delayed (not lost) when the shed is full, re-queued just after the next event using `eps()` offset
- **Multiple dispatch** on event types (`Arrival`, `Comp`) for clean separation of logic
- **Flexible distribution support** — inter-arrival, machining and assembly times each accept different distributions via parameter array length (1 = Exponential, 2 = Pareto or Normal)
- **Seeded RNG** via `StableRNGs.jl` for full reproducibility across all 800 runs

## Skills Demonstrated

`Julia` · `Discrete-Event Simulation` · `Monte Carlo Methods` ·
`Statistical Calibration` · `Q-Q Plots` · `Method of Matching Moments` ·
`Pareto / Normal / Exponential Distributions` · `Ensemble Averaging` ·
`Windowed Time-Series Analysis` · `Capacity Constraint Modelling` ·
`Decision Analysis` · `Technical Reporting`