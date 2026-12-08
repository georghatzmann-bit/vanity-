# Gaming Lab fixtures (tests/Lab.Tests.ps1)

- `presentmon-2.6.1-gta5.csv` – PresentMon 2.6.1 console output with the default switches, column for
  column as `PresentMon/CsvOutput.cpp` (tag v2.6.1) writes it: GTA5.exe with its main swap chain
  (1200 frames of 7.4/8.6 ms, three 40 ms hitches and one 24 ms frame, two frames not displayed = `NA`),
  a small overlay swap chain of the same process and a second process. Expected values are asserted
  in the tests (avg FPS, lows, percentiles, stutters, present mode, CPU limit).
- `fake-presentmon.ps1` – stands in for `PresentMon-2.6.1-x64.exe` in the runner test: reads the
  same switches VELOX passes (`--process_id`/`--process_name`, `--output_file`, `--timed`), waits a
  moment and writes the CSV above.
- `cpu-7950x3d.json` – L3 cache topology of a dual-CCD Ryzen X3D (96 MB + 32 MB) for the X3D tests
  (`$ctx.LabCpuFixture`; Testmodus: `VELOX_LAB_CPU`).
