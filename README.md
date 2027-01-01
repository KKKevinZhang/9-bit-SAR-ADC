# 9-bit Differential SAR ADC in TSMC 65 nm

We designed a 1 V charge-redistribution SAR ADC, integrated it with six other converters on a shared die, and measured the fabricated core on a custom two-board platform. A removable daughterboard carries the wire-bonded die. The motherboard drives the analog inputs and connects the ADC to an automated test bench.

<p align="center">
  <img src="silicon/figures/die.jpg" width="37%" alt="Microscope view of the fabricated seven-core die and its bond wires">
  <img src="silicon/figures/setup.jpg" width="60%" alt="Two-board ADC assembly connected to the bench supply, waveform generator, DSLogic analyzer and acquisition laptop">
</p>

| Stage | Key results |
|---|---|
| Simulation | **49.93 dB SNR** after layout extraction and fill · **260.7 µW** average simulated core power |
| Silicon at 2 MS/s | **42.39 dB SNDR** at 2 kHz · **41.99 dB SNDR** at 249 kHz |

## 1. Architecture and circuit design

The converter targets **9 bits at 10 MS/s** with a 2 V peak-to-peak differential input centered at 0.5 V common mode. One ideal code step corresponds to 3.906 mV across the differential inputs.

![Differential signal path through the capacitor arrays, comparator and SAR feedback logic](images/architecture_diagram.png)

During sampling, the two capacitor arrays store the input voltages while the comparator inputs sit at common mode. During conversion, the comparator resolves the sign of the differential residue. The SAR controller uses each decision to switch a binary-weighted capacitor and set up the next comparison. Nine decisions produce one parallel output word.

| Block | Implementation | Performance or function |
|---|---|---|
| [Capacitive DAC](design.md#capacitive-dac-cdac) | Two binary-weighted MOM arrays with 5 fF units, dummy capacitors and matched routing | Extracted weight mismatch below 0.2% in magnitude |
| [Dynamic comparator](design.md#comparator) | Clocked input pair and regenerative latch with symmetric device placement | 200 ps delay and −2.33 mV mean input offset at the typical corner |
| [SAR controller](design.md#sar-controller-and-mux) | Verilog RTL synthesized in Genus and placed and routed in Innovus | Sequences the DAC switches and registers each decision from MSB to LSB |

## 2. Core layout and simulation

The core fits within **690 µm × 350 µm**. The floorplan separates the switching logic from the capacitor arrays and comparator. Matched routes on the differential nodes keep the two halves of the signal path electrically balanced.

<p align="center">
  <img src="images/SAR_ADC_layout.png" width="80%" alt="Completed mixed-signal ADC core layout with capacitor arrays, comparator and SAR logic">
</p>

### Verification and simulation

We used Calibre xRC to extract resistance, capacitance and coupling capacitance. We checked the effective DAC weights, simulated comparator offset and delay across process corners, and reran the converter after metal fill. The saved Cadence spectrum reports **49.93 dB** using `spectrum_snr`. The measured SNDR below includes harmonic power in its denominator.

![Cadence post-fill output spectrum with the saved SNR calculation](images/fft_spectrum.png)

[Core layout, extraction and corner results](design.md#layout-methodology) · [Comparator Monte Carlo results](design.md#comparator)

## 3. Seven-core integration and tape-out

Seven independently designed ADCs share one pad ring. Each core has separate analog inputs, supply and common-mode connections. To conserve digital pads, ten parallel multiplexer paths route the selected core’s nine data bits and end-of-conversion signal to a common output bus.

![Seven ADC cores, shared output selection and peripheral pads in the full-chip layout](images/top_level_chip.png)

The full-chip layout uses a **90 µm pad pitch** and groups the digital outputs on one side of the die. Integration included power routing, corner decoupling, metal fill, DRC, LVS and density review. Our converter occupies **position 6** from the top. That position determines both the analog connections and the digital selection on the test boards.

[Full-chip floorplan, pad assignment and physical verification](design.md#top-level-tape-out)

## 4. Wire bonding and two-board evaluation platform

<p align="center">
  <img src="silicon/figures/daughter.png" width="17%" alt="Removable daughterboard PCB with two rows of header connections">
  <img src="silicon/figures/bonds.png" width="26%" alt="Bond map connecting die pads to the daughterboard">
  <img src="silicon/figures/board-front.png" width="53%" alt="Four-layer motherboard with the daughterboard sockets and analog and digital interfaces">
</p>

*From left to right, the daughterboard layout, die-to-board bond map and motherboard.*

**Daughterboard.** Bond wires connect the die pads to the PCB. Two rows of headers bring the analog inputs, supply rails, selection pins, clock and output bus down to the motherboard. The daughterboard lets us exchange dies while keeping the same analog front end and cabling.

**Motherboard.** The LT6200 low-pass filter feeds an LT1994 driver that converts the generator’s single-ended sine wave into a differential signal. Jumpers route the signal, 1 V supply and 0.5 V common mode to core 6. Setting `MUX[2:0] = 101` selects the matching digital outputs, which pass through an SN74LVC827A buffer to the logic analyzer.

[Board schematics, bond map and PCB layers](silicon/hardware.md) · [Assembled boards](silicon/figures/bench.jpg) · [59-pin map](silicon/data/pins.csv)

## 5. Automated bench validation

We first tested the spectral and histogram analysis on a commercial ADS8860 evaluation board. Comparing two sources at the same nominal input frequency showed how source harmonics affect measured SNDR. We then applied the same analysis principles to our fabricated ADC.

1. **Drive the ADC.** MATLAB programs the input tone and sampling clock over VISA/SCPI and records the generator settings for each run.
2. **Capture conversions.** A Python helper records nine data lines, the conversion marker and clock on a DSLogic U3Pro16 at 250 MS/s. The decoder reconstructs one 9-bit offset-binary word per conversion.
3. **Measure performance.** The analysis computes spectra, sweeps input frequency and reconstructs code transitions from a sine histogram. A separate clock sweep pairs current-monitor and DUT voltage readings from the oscilloscope.

[Reference-board experiments](silicon/reference.md) · [Instrument connections and acquisition sequence](silicon/acquisition.md)

## 6. Measured silicon performance

At **2 MS/s**, increasing the input frequency from 2 kHz to 249 kHz changed SNDR by just **0.40 dB**. Each spectrum uses 400,018 conversions at approximately −0.1 dBFS. The second harmonic is the largest spur in both records.

| Input | SNR | SNDR | SFDR | THD | ENOB |
|---|---:|---:|---:|---:|---:|
| [2 kHz](silicon/data/2k.csv) | 50.55 dB | 42.39 dB | 45.49 dBc | 0.70% | 6.75 bits |
| [249 kHz](silicon/data/249k.csv) | 50.73 dB | 41.99 dB | 45.10 dBc | 0.74% | 6.68 bits |

<p align="center">
  <img src="silicon/figures/tone-2k.png" width="49%" alt="Measured codes and FFT with a 2 kHz input">
  <img src="silicon/figures/tone-249k.png" width="49%" alt="Measured codes and FFT with a 249 kHz input">
</p>

| [Input-frequency sweep](silicon/results.md#input-frequency-sweep) | [Local linearity](silicon/results.md#local-linearity) | [Supply power](silicon/results.md#rail-power) |
|---|---|---|
| ![SNDR versus input frequency](silicon/figures/sweep.png) | ![Local DNL and INL](silicon/figures/linearity.png) | ![Monitored rail power versus clock setting](silicon/figures/power.png) |
| **41.63–42.02 dB SNDR** across 21 inputs from 1 to 100 kHz at 2 MS/s. | **−1.00 to +3.06 LSB DNL** and **−4.21 to +1.23 LSB INL** from a 997.3 Hz sine test spanning codes 19–498. | **150.25–177.65 µW** on the monitored 1 V path across 21 nominal clock settings from 1 kHz to 10 MHz. |

The power sweep uses the generator clock setting as its horizontal axis. Dynamic tests used 1 and 2 MS/s. The monitored rail and the simulated core have different power boundaries and operating conditions.

## Project guide

| Topic | Detailed documentation and files |
|---|---|
| IC design | [Conversion sequence and circuits](design.md) · [Layout and extraction](design.md#layout-methodology) · [Tape-out](design.md#top-level-tape-out) |
| Evaluation hardware | [Daughterboard, motherboard and signal path](silicon/hardware.md) · [Reference ADC tests](silicon/reference.md) |
| Bench automation | [Measurement procedure](silicon/acquisition.md) · [MATLAB and Python code](silicon/bench/README.md) · [Reference-board code](silicon/reference-bench/README.md) |
| Results and reproduction | [Measurement report](silicon/results.md) · [Data index](silicon/replay.md#data-index) · [Offline replay](silicon/replay.md) |

To verify the published measurements without instruments, run `python silicon/verify.py` from the repository root with Python 3 and NumPy installed.

## Team and credits

**UC San Diego · ECE 266A and ECE 266B · Group 3**

**Huayu Zhang and Juntao Chen** designed the converter and evaluation platform together. Huayu Zhang also planned the pad ring, routed the seven-core top level and performed full-chip physical verification. Six other teams contributed the remaining ADC cores.
