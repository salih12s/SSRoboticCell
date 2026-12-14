# SSRoboticCell
**CNC machine tending and quality sorting in a virtual production cell**  
Hüseyin Salih Saydam · ABB RobotStudio · RAPID · Siemens S7-1200 / PLCSIM · WinCC Unified

[Türkçe](README.md) · [Download the silent demo](https://raw.githubusercontent.com/salih12s/SSRoboticCell/main/media/SSRoboticCell-Demo.mp4) · [Station files](robotstudio/)

![RobotStudio cell](media/cell.jpg)

A simulated ABB IRB 1200 picks a blank from a conveyor, loads a CNC fixture, retrieves the released part and sorts it using simulated inspection signals. The project follows one operator command through the PLC, robot controller and final counter readback.

## Recorded batch

| Measurement | Observed result |
|---|---|
| Accepted start to PLC Done | 04:59:15 → 05:11:10 on 14 December 2026, local time |
| Batch | 30 parts in 715 s, 23.8 s per part on average |
| Disposition | 25 OK and 5 NOK, with rejects at positions 4, 9, 15, 22 and 28 |
| Start timing | 405 ms from bridge sampling the request to RAPID acceptance |
| At completion | State 40, fault 0, connected, total 30 |

The start measurement excludes the time between pressing the HMI button and the bridge reading it. Batch time includes the simulated machine sequence. The five rejects belong to the simulated test scenario.

[Readback by part](evidence/batch.csv) · [Run and recovery log](evidence/session.log)

## Control architecture

~~~mermaid
flowchart LR
  H[WinCC Unified] <-->|HMI tags| P[S7-1200 in PLCSIM]
  H <-->|Open Pipe| B[Windows bridge]
  B <-->|ABB PC SDK| V[Virtual controller]
  V <-->|I/O| S[RobotStudio cell]
~~~

The PLC owns the state machine. The bridge reads the start request, checks the local virtual controller and publishes counts and heartbeat. RAPID checks gripper feedback, fixture occupancy, inspection signals and bin feedback. The CNC and inspection process are simulated. This build uses a Windows bridge and has no direct PROFINET link between the PLC and ABB controller.

| PLC state | Meaning |
|---|---|
| 00 / 10 | Idle / ready for a fresh request |
| 20 / 30 | Awaiting confirmation / running |
| 40 | Completed batch with verified total |
| 90 | Latched fault requiring recovery and operator reset |

## Failure and recovery

At 05:11:35, 25 seconds after the PLC confirmed completion, an Open Pipe timeout interrupted the result hold. The original worker exited. A reset-only recovery path was added after this event. With the robot stopped at home and the completed lot verified, it restored communication without allowing a new start. The operator reset returned the PLC to idle at 05:15:07. This was a recovery of the recorded session. Repeated unattended batches have not been validated. The simulation uses one batch per virtual controller session.

## Inspect and test offline

Use Python 3.11 and PowerShell 7 from the repository root. No ABB or Siemens installation is needed for these checks.

~~~sh
python evidence/check.py
python plc/Replay.py
pwsh -NoProfile -File bridge/Mock.ps1
pwsh -NoProfile -File bridge/VerifyGrip.ps1
pwsh -NoProfile -File bridge/TestAlarms.ps1
~~~

- **evidence/** checks the recorded per-part counts against the bridge log. Timing comes from the log, not a benchmark suite.
- **plc/** includes the SCL state machine, tag mapping and an offline replay of a supported SCL subset. The replay fixture is separate from the recorded batch.
- **rapid/** contains source snapshots for the lot sequence, targets and gripper. Persistent initial values reflect a saved simulation.
- **bridge/** contains the communication logic and offline tests. Live execution is disabled in this review copy. Machine-specific paths and controller identifiers are removed.

The [station archive](robotstudio/M6-Station.zip) includes 18 project libraries. The ABB gripper library, virtual controller, vendor runtimes, credentials and installer are excluded. This copy has not been commissioned or opened on a second machine. This repository is a simulation portfolio and does not establish physical commissioning or machinery safety validation.

## Follow-up recording

![Inside the simulated cell](media/pick.jpg)

The motion footage comes from a **separate recording session**. Its first request exceeded the bridge start-check limit and did not start RAPID. A fresh request was accepted at 05:29:02. PLC readback reached 11 (9 OK, 2 NOK) before the Open Pipe timeout at 05:33:44. The virtual controller continued independently. This is a failed integration run. See [recording log](evidence/recording.log).

RobotStudio reported collisions involving UpFinger and the CNC04_Shuttle and QC05_Vision models. The outer frame was hidden temporarily for a cutaway view and then restored. Mechanical clearance remains unresolved. An HMI reset is an acknowledgement and cannot stop a running robot.
