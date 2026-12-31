# ECE 266B Lab 3 - Group 3 Measurement Code

Juntao Chen and Huayu Zhang

## Setup

- MATLAB R2023b or later; Instrument Control Toolbox and a VISA driver.
- Python 3.12, DSLogic U3Pro16, Keysight 33532A or Tektronix AFG3022C/3052C, and Keysight MSO-X 3104G for power measurements.
- Connect data D0-D8 (LSB to MSB), EOC D9 and CLK D10 to the logic analyzer. See the [instrument and channel map](../acquisition.md). Close DSView before automatic capture. Confirm the board voltage levels and timing before enabling the generator.

In a terminal opened in this folder:

```powershell
python -m venv .venv-dslogic
.\.venv-dslogic\Scripts\python.exe -m pip install -r requirements.txt
.\.venv-dslogic\Scripts\python.exe capture_dslogic.py --list
```

## MATLAB commands

Open this folder in MATLAB. `visadevlist` lists attached VISA instruments. The default configuration discovers the generator and scope when one supported device of each type is present. Set `cfg.generator` or `cfg.monitorScope` to a resource name if needed.

```matlab
page2_spectrum_2k
page3_spectrum_250k
page4_frequency_sweep
page5_power_sweep
page6_linearity
```

Each entry point accepts `cfg = lab3_config(page)` for its report page. Example:

```matlab
cfg = lab3_config(2);
folder = page2_spectrum_2k(cfg);
```

Page 3 uses the measured 249 kHz input. Pages 4 and 5 use 21 logarithmic sweep points. Treat the defaults as starting settings for this setup. The generator uses the calibrated load convention; confirm CH1 High-Z and CH2 50 ohms for Pages 2-4 and 6, and both channels 50 ohms for Page 5. Check the actual ADC input swing and stable read window for a different bench. For Page 5, connect current monitor VCM to GND, CH1 to monitor output and CH2 to the 1 V DUT rail. Use DC coupling, high-impedance scope inputs and a 10 ms/div timebase. The sensitivity is 10,000 V/A. The sweep uses the generator clock readback and records the measured 1 V rail power.

Results are stored in `results/`. To analyze an existing CSV without instruments, use `replay_capture(file, page, tone, cfg)`. To use manual DSView export, set `cfg.captureMode = "manual"`. Run `selftest_lab3` for synthetic offline checks.
