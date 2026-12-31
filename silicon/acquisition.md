# Automated silicon characterization

[Project](../README.md) · [Board interfaces](hardware.md) · [Measured results](results.md) · [Replay guide](replay.md)

A MATLAB controller coordinates the two generator channels, the digital acquisition helper and the oscilloscope. Each measurement starts with a programmed stimulus and ends with a record of the applied settings, the measured quantities and the figure or table derived from them.

## Instrument and channel map

| Instrument | Connection | Role |
|---|---|---|
| Tektronix AFG3052C | CH1 to AIN, CH2 to CLK | Dedicated 2 kHz and 249 kHz records |
| Tektronix AFG3022C | CH1 to AIN, CH2 to CLK | Input-frequency sweep and 997.3 Hz histogram |
| DSLogic U3Pro16 | D0–D8 data, D9 EOC, D10 clock | Simultaneous 250 MS/s acquisition on eleven channels |
| Keysight 33532A | Analog stimulus and clock | 21 logarithmically spaced clock settings |
| Keysight MSO-X 3104G | CH1 monitor output, CH2 DUT rail | Paired readings for the 1 V supply power |

![Measurement assembly with the removable daughterboard and analyzer connections](figures/bench.jpg)

## From a programmed tone to a spectrum

1. **Configure the source.** The [generator driver](bench/+lab3/generator.m) selects the SCPI commands for the connected model. It programs the sine wave and sampling clock, reads back the frequency, amplitude, offset, duty cycle and load, then waits for settling.
2. **Acquire the parallel output.** The [Python helper](bench/capture_dslogic.py) records all eleven logic channels on a common time base. A nominal 200 ms capture at 250 MS/s spans approximately 50 million logic samples. The CSV stores state changes and their timestamps.
3. **Reconstruct the conversion sequence.** The [MATLAB decoder](bench/+lab3/decode.m) identifies falling EOC edges during the high phase of CLK. It associates each accepted event with a clock cycle and samples the data at the configured offset. D0 has weight 1 and D8 has weight 256. The nine-bit offset-binary word is the sum of the asserted weights.
4. **Calculate the frequency axis.** The reciprocal of the mean interval between accepted EOC events gives the conversion rate. For the low-frequency record the measured rate is 2,000,016.16 S/s. Dividing by 400,018 words gives approximately 5 Hz per FFT bin.
5. **Save the result.** The [analysis routine](bench/+lab3/report.m) exports the measured tone, fundamental level, harmonic powers and dynamic metrics. The [sweep controller](bench/+lab3/run.m) collects one row per frequency and supports resuming a run with the same settings.

## Three measurement paths

| Experiment | Fixed conditions | Independent variable | Output |
|---|---|---|---|
| Dynamic sweep | Nominal 2 MS/s and approximately −0.59 dBFS | Input from 1 to 100 kHz | [21 spectral results](data/sweep.csv) |
| Code density | Nominal 2 MS/s and a 997.3 Hz sine | Output code | [512-bin histogram and local linearity](data/static_linearity.csv) |
| Rail power | 137 Hz stimulus and grounded monitor reference | Nominal clock from 1 kHz to 10 MHz | [105 reading pairs](data/monitor.csv) and [21 mean powers](data/power.csv) |

The power routine acquires both voltages from the same oscilloscope acquisition, converts the monitor output to current and forms a power product for each pair. The horizontal axis uses generator readback. The spectral measurements use the EOC-derived sample rate.

## Bench checks

- Set the core select to 101 and checked the differential swing around 0.5 V.
- Verified the nine data weights and conversion cadence with the captured clock.
- Confirmed the grounded monitor reference and the 10,000 V/A sensitivity.

The [replay guide](replay.md) provides an offline workflow with measured code streams and a logic excerpt. The [bench setup](bench/README.md) lists hardware requirements and the MATLAB entry points.
