# 9-bit Differential SAR ADC in TSMC 65 nm

## Project Overview

We designed a **9-bit differential SAR ADC** in TSMC 65 nm, integrated it with six other converters on a shared die, and characterized the fabricated core on a custom two-board platform. At **2 MS/s**, the converter delivered **42.39 dB SNDR at 2 kHz** and **41.99 dB at 249 kHz**.

<p align="center">
  <img src="silicon/figures/die.jpg" width="37%" alt="Microscope view of the fabricated seven-core die and its bond wires">
  <img src="silicon/figures/setup.jpg" width="60%" alt="Two-board ADC assembly connected to the bench supply, waveform generator, DSLogic analyzer and acquisition laptop">
</p>

*Left, the seven-core die after wire bonding. Right, the daughterboard mounted on the motherboard during digital acquisition.*

### Specifications and Results

| Stage | Parameter | Value and conditions |
|---|---|---|
| **Design** | Process and resolution | TSMC 65 nm CMOS · 9-bit differential charge-redistribution SAR |
| | Supply and common mode | 1 V core supply · 0.5 V input common mode |
| | Differential input range | 2 Vpp nominal · 3.90625 mV per ideal LSB |
| | Sampling rate target | **10 MS/s** |
| | CDAC | Binary-weighted MOM arrays · 5 fF unit capacitor |
| | Core footprint | Within 690 µm × 350 µm |
| | Top-level integration | 7 independent cores · 30 multiplexers · 9 data pads plus EOC |
| **Extraction and simulation** | CDAC weight mismatch | Below 0.2% in magnitude after extraction |
| | Comparator input offset | **−2.33 mV** Monte Carlo mean at TT |
| | Comparator delay | **200 ps** at TT · 158 ps at FF · 273.5 ps at SS |
| | Post-fill spectrum | **49.93 dB** (Cadence plot labeled `spectrum_snr`) |
| | Average core power | **260.7 µW** simulated |
| **Measured silicon** | Dynamic test conditions | **2 MS/s** · 400,018 conversions per tone · approximately −0.1 dBFS |
| | 2 kHz input | **42.39 dB SNDR · 6.75 bits ENOB** · 50.55 dB SNR · 45.49 dBc SFDR |
| | 249 kHz input | **41.99 dB SNDR · 6.68 bits ENOB** · 50.73 dB SNR · 45.10 dBc SFDR |
| | Input-frequency sweep | 41.63–42.02 dB SNDR over 21 points from 1 to 100 kHz |
| | Local DNL | −1.00 to +3.06 LSB over codes 20–497 |
| | Local INL | −4.21 to +1.23 LSB at transitions into codes 20–498 |
| | Monitored 1 V path | **150.25–177.65 µW** across nominal clock settings from 1 kHz to 10 MHz |

**On this page**

[Architecture](#architecture) · [CDAC](#capacitive-dac-cdac) · [Comparator](#comparator) · [SAR and MUX](#sar-controller-and-mux) · [Layout](#layout-methodology) · [Simulation](#verification-and-simulation) · [Tape-out](#top-level-tape-out)

[Boards](#evaluation-hardware) · [Measurement method](#measurement-methodology) · [Automation](#test-automation) · [Spectra](#silicon-measurements) · [Linearity](#static-linearity) · [Power](#supply-power) · [Summary](#performance-summary)

---

## Architecture

Two capacitor arrays sample the differential input and generate the trial voltages for a single dynamic comparator. A successive approximation register (SAR) closes the feedback loop. The controller makes nine decisions per sample, reusing the same comparator for every bit.

<p align="center">
  <img src="images/architecture_diagram.png" alt="Differential SAR signal path and control loop">
</p>

### Operational Workflow

1. **Sample.** The bottom plates of the two CDACs track the positive and negative inputs. The top plates connect to the comparator inputs and sit at the common-mode voltage.
2. **Hold.** Opening the common-mode switches leaves the top plates floating. Switching the bottom plates redistributes the stored charge and establishes the differential residue.
3. **Resolve nine bits.** The comparator determines the sign of the residue. The controller records the decision and switches the corresponding capacitor between reference and ground. Each successive trial adjusts the residue by a smaller binary weight, from MSB to LSB.
4. **Read the result.** The external clock sets the sampling cadence. After the nine internal decisions, the selected core presents one parallel 9-bit offset-binary word and an end-of-conversion (EOC) signal at the shared pads.

---

## Block-Level Design

### Capacitive DAC (CDAC)

Each differential half uses a **binary-weighted MOM capacitor array** with a **5 fF unit capacitor**. At the midscale transition from code 255 to 256, the MSB replaces all eight lower bits. The ideal difference is only one LSB. This makes the relative weight of the MSB and the sum of the lower weights especially important for local linearity.

**Layout approach.** Symmetric column placement simplifies upper-metal routing. The electrical comparison uses effective capacitance including coupling, since equal unit counts can still leave unequal binary weights.

**Matching techniques**

- **Dummy Capacitor Ring** — Extensive dummy capacitors were placed around the outermost boundaries and above LSBs (e.g., bit 0 to 5) to mitigate edge effects.
- **Parasitic Balancing** — Horizontal M2 wires connecting top nodes were routed *above* dummy devices, while bottom node wires were routed *below*, explicitly matching the coupling capacitance (CC).
- **Extracted matching** — Across all binary-weighted caps, the reported extracted mismatch magnitude was **below 0.2%**. The plot below compares effective weights after layout extraction.

<p align="center">
  <img src="images/cdac_layout.png" alt="CDAC unit cells, dummy devices and array routing">
</p>
<p align="center">
  <img src="images/cdac_mismatch.png" alt="Extracted capacitor weight errors">
</p>

---

### Comparator

The dynamic comparator uses a symmetric layout to minimize systematic mismatch.

**Representative dynamic comparator schematic**

<p align="center">
  <img src="images/comparator_schematic.png" alt="Representative dynamic comparator with differential input stage, clocked reset devices, regenerative latch, and differential outputs">
</p>

**Operating principle**

- **Reset / Precharge (Clk_c = 0)** — The input-stage tail NMOS is off, and the PMOS reset devices precharge A+ and A- high. The latch reset NMOS devices, driven by the complementary clock, pull B+ and B- low. Both buffered outputs are high during reset and do not represent a valid decision.
- **Evaluation (Clk_c = 1)** — Precharge and latch-reset devices turn off, while the input-stage tail NMOS turns on. The circuit starts a new comparison from its reset state.
- **Differential Input Stage (left)** — Vin+ and Vin- control the input-pair currents. Their difference produces unequal discharge rates at A- and A+, creating the initial differential signal that drives the latch.
- **Regenerative Positive-Feedback Latch (right)** — The A nodes control the latch's PMOS input devices. Cross-coupled transistors reinforce the resulting imbalance at B+ and B-, rapidly resolving it into opposite logic levels.
- **Differential Outputs** — The output inverters buffer B- and B+ as Vo+ and Vo-. After regeneration, these complementary outputs encode the comparison result for capture by the SAR logic before the next reset.

**Layout techniques**

- **Interdigitation** — Adopted **ABBA and BAAB patterns** for the differential input pair (W = 2 µm, 2 fingers, m = 4) to cancel linear process gradients.
- **Dummy Devices** — Identically sized dummy devices (W = 2 µm) were placed on the outer edges of the active fingers to maintain identical physical stress environments.
- **Custom Parasitic Tuning** — Extended the M2 routing of the FP node perpendicular to the guard ring, and the FN node parallel to the guard ring, to balance parasitic capacitance and coupling on the two nodes.

**Simulation**

We used ADE XL mismatch Monte Carlo simulations with extracted parasitics to evaluate input-referred offset. At the typical corner, the mean offset magnitude is about 0.60 of the nominal 3.906 mV ADC step. The table separates that mean from propagation delay at each process corner.

| Corner | Mean Offset | Propagation Delay |
|--------|------------|------------------|
| **TT** | **-2.33 mV** | **200.0 ps** |
| **SS** | -0.50 mV | 273.5 ps |
| **FF** | -3.52 mV | 158.0 ps |

<p align="center">
  <img src="images/comparator_layout.png" alt="Interdigitated comparator layout and matched routing">
</p>
<p align="center">
  <img src="images/monte_carlo_offset.png" alt="Post-layout comparator offset distribution">
</p>

---

### SAR Controller and MUX

The controller captures the comparator output and drives the CDAC switches for the next trial. We wrote the RTL in **Verilog**, synthesized it with **Cadence Genus** and completed placement and routing in **Cadence Innovus**.

**Shared digital outputs.** Sending all seven converters directly to pads would require 70 output connections. The chip instead exposes ten parallel signals and uses three select lines. Each of the nine data paths and the EOC path uses two 4-to-1 multiplexers followed by one 2-to-1 multiplexer, for **30 multiplexers** in total. All ten paths select the same converter.

M6 carries most horizontal connections in the MUX network. M5 and M7 carry the vertical routes.

<p align="center">
  <img src="images/sar_controller_layout.png" alt="Digital implementation of the SAR controller">
</p>

---

### Output Buffers

To drive the long on-chip traces from the SAR ADC digital outputs to the pad ring, a customized buffer array was implemented. Buffers were systematically inserted approximately every 500 µm along long signal paths. The repeaters limit the load driven by each stage. Antenna-rule checks and metal jumpers address fabrication constraints separately.

---

## Layout Methodology

The following routing practices were used across the design.

| Practice | Purpose |
|---|---|
| **Orthogonal Routing** | Odd metals (M1/M3) vertical, Even metals (M2/M4) horizontal for clean DRC. |
| **Signal Isolation** | Strict separation between the "Quiet Zone" (CDAC & comparator) and "Noisy Zone" (SAR logic). |
| **Parasitic Equalization** | Matched trace geometries for FN/FP and INN/INP nets to equalize RC delays. |
| **Substrate Taps & Rings** | Used guard rings for sensitive analog cores and dense local substrate taps for digital cells (e.g., inverters) to optimize area. |

**ADC footprint** — within 690 µm × 350 µm

<p align="center">
  <img src="images/SAR_ADC_layout.png" alt="Mixed-signal core floorplan">
</p>

---

## Verification and Simulation

We extracted resistance, capacitance and coupling capacitance with **Calibre xRC**. At block level, we checked CDAC weights, comparator offset and decision time. At converter level, we ran transient noise simulations on the assembled ADC and evaluated the output spectrum again after dummy metal fill.

<p align="center">
  <img src="images/fft_spectrum.png" alt="Post-fill Cadence spectrum showing 49.93 dB">
</p>

The post-fill result was **49.93 dB**, and the simulated core consumed **260.7 µW** on average. The saved Cadence plot labels the result `spectrum_snr`. The original report calls it SNDR, but the saved plot does not establish the harmonic mask. The silicon measurements below give separate SNR and SNDR values with explicit harmonic integration.

---

## Top-Level Tape-Out

The final die contains seven independent ADC cores. Each core has its own analog input pair, common-mode connection and supply. All seven share a pad frame, clock and digital readout. Our converter occupies **position 6 from the top**, which sets the board connections used during testing.

### Full-chip integration contributions

Huayu Zhang independently routed the top level and performed full-chip physical verification.

- **Floorplanning.** The seven cores form a vertical stack. Rotating the two largest cores at the top and bottom aligned their interfaces with available pads. The smallest core sits in the center, leaving space for the MUX and routing.
- **Pad ring.** Analog inputs, supplies and grounds occupy the left, top and bottom edges. Digital I/O occupies the right edge. Adjacent pads use a **90 µm center-to-center pitch**.
- **Power distribution.** The team planned the global supply network and used the four open corner regions for decoupling capacitors.

<p align="center">
  <img src="images/top_level_chip.png" alt="Seven-core die floorplan and shared pad ring">
</p>

### Physical verification

Full-chip checks included Calibre DRC and LVS, antenna-rule checks and metal bridges on affected routes. We applied dummy fill across M1–M9 and AP, reviewed metal density by layer and documented the M8 and M9 density exceptions for waiver review.

<p align="center">
  <img src="images/density_verification.png" alt="Full-chip metal density checks">
</p>

---

## Evaluation Hardware

### Daughterboard and wire bonding

The die sits on a removable daughterboard. Bond wires connect its pads to PCB traces that fan out to two rows of headers. Plugging this board into the motherboard connects the chip to the input driver, supplies, clock and logic analyzer. The same motherboard can test another bonded die without changing the analog front end.

<p align="center">
<img src="silicon/figures/daughter.png" width="22%" alt="Daughterboard PCB">
<img src="silicon/figures/bonds.png" width="33%" alt="Bond-wire routing diagram">
<img src="silicon/figures/die.jpg" width="40%" alt="Microscope view after wire bonding">
</p>

*Left to right, the daughterboard layout, planned wire bonds and fabricated die after bonding.*

### From the floorplan to core selection

| Core position, top to bottom | 1 | 2 | 3 | 4 | 5 | **6** | 7 |
|---|---|---|---|---|---|---|---|
| Design group | 8 | 7 | 23 | 22 | 10 | **3** | 5 |
| MUX[2:0] | 000 | 001 | 010 | 011 | 100 | **101** | 110 |

Our ADC is sixth in the physical stack. With zero-based digital selection, its address is **101**. Two separate settings connect the correct analog stimulus and read back the corresponding digital word.

| Interface | Die pins | Connection for our core |
|---|---|---|
| Analog input and bias | 31–33 | Route VCM6, INP6 and INN6 through the motherboard jumpers |
| Analog supplies | 34–36 | Connect AVDDESD6, AVDD6 and AVSS6 |
| Digital selection | 45–47 | Set S2 high, S1 low and S0 high |
| Conversion outputs | 48–57 | Route EOC and D8 through D0 to the output buffer |
| Sampling clock | 58 | Drive CLKIN and monitor it alongside the data |

### Motherboard and analog front end

![Motherboard schematic showing the input filter, differential driver, selectable rails, clock and digital outputs](silicon/figures/schematic.png)

**Input filtering.** The single-ended source enters at SMA5. U4, an LT6200, implements a unity-gain second-order Sallen–Key low-pass filter. With two 1 kΩ resistors and nominal 20 pF and 40 pF capacitors, the design gives a pole frequency of **5.63 MHz** and a quality factor of **0.707**. The schematic uses 39 pF for the nominal 40 pF branch. LTspice predicted −3.4 dB at 5 MHz and −35.1 dB at 50 MHz. The 2 MS/s characterization used controlled sine waves because this filter passes frequencies above the 1 MHz Nyquist limit.

**Differential drive.** U3, an LT1994, converts the filtered signal to two opposite-polarity outputs centered at 0.5 V. Series resistors isolate the amplifier from the sampling load. The differential capacitor stores charge locally for the CDAC and adds a settling load to the driver. At TP15 and TP16, we used both legs to check the drive conditions.

| Quantity | Calculation | Nominal value |
|---|---|---|
| Differential swing | Peak-to-peak value of P − N | 2 Vpp from two 1 Vpp legs |
| Common mode | (P + N) / 2 | 0.5 V |
| Ideal step | Differential span / 512 | 3.90625 mV |

**Supply and readout.** The motherboard distributes the external 1 V, 0.5 V and 2.5 V rails. A TPS60403 charge pump provides the negative driver supply. Supply links give access to individual branches for current measurement. An SN74LVC827A buffers the nine data lines and EOC for the analyzer. The clock enters separately at SMA4.

### Four-layer PCB and assembly

The motherboard uses a 62 mil FR-4 stackup with 1 oz copper. The outer layers carry components and signals. The inner layers distribute ground and power. The output routing uses nominal 50 Ω traces, series damping and length matching to control reflections and inter-bit skew. A representative output trace measures 17.5 mm long and 0.447 mm wide.

| Motherboard front | Motherboard back |
|---|---|
| ![Motherboard component side with driver and daughterboard sockets](silicon/figures/board-front.png) | ![Motherboard back side](silicon/figures/board-back.png) |
| **Top routing** | **Internal ground** |
| ![Top signal layer](silicon/figures/top.png) | ![Ground layer](silicon/figures/ground.png) |
| **Internal power** | **Bottom routing** |
| ![Power layer](silicon/figures/power-plane.png) | ![Bottom signal layer](silicon/figures/bottom.png) |

<p align="center">
  <img src="silicon/figures/bench.jpg" width="80%" alt="Populated motherboard with the narrow daughterboard installed and logic probes attached">
</p>

*The narrow board carries the bonded die. The larger board underneath routes the stimulus, clock and supplies and brings the buffered bus out to the analyzer.*

---

## Measurement Methodology

### Reference experiments on a commercial ADC

Before characterizing our chip, we tested the measurement method with a **16-bit ADS8860** on the TI PLABS-SAR evaluation module. The reference ADC ran at 1 MS/s with a 5 V reference and 262,144 samples per record. These experiments helped us choose the source checks, frequency points and histogram analysis for the 9-bit ADC.

![Reference ADC spectra with the PSI and Tektronix sources](silicon/figures/evm-page1_spectra.png)

| Source near 2 kHz | Reconstructed swing | SNR | SNDR | SFDR |
|---|---:|---:|---:|---:|
| TI PSI | 4.637 Vpp | 92.39 dB | 89.04 dB | 92.72 dBc |
| Tektronix AFG | 4.655 Vpp | 91.25 dB | 83.38 dB | 84.64 dBc |

The two sources produced nearly the same swing, yet SNDR differed by **5.66 dB**. The second harmonic was about 8 dB stronger relative to the fundamental with the AFG. This comparison shows why a measured spur has to be interpreted in the context of the whole input path.

- **Frequency response.** A 37-point sweep from 100 Hz to 250 kHz held the source setting fixed. The reconstructed ADC input fell from about 4.95 Vpp to 0.30 Vpp through the evaluation board’s filter. We therefore recorded the observed fundamental level at every frequency on the custom bench.
- **Code density.** Combining 49 records per source gave 12,845,056 samples per source. We used those histograms to study how the source and fit convention affect estimated transition levels. For the fabricated ADC, we use a local endpoint fit over the supported transitions.

## Test Automation

### Instruments and data flow

| Instrument | Connection | Role |
|---|---|---|
| Tektronix AFG3052C | CH1 to AIN, CH2 to CLK | Dedicated 2 kHz and 249 kHz records |
| Tektronix AFG3022C | CH1 to AIN, CH2 to CLK | Input-frequency sweep and 997.3 Hz histogram |
| DSLogic U3Pro16 | D0–D8 data, D9 EOC, D10 clock | Simultaneous 250 MS/s acquisition on eleven channels |
| Keysight 33532A | Analog stimulus and clock | 21 logarithmically spaced clock settings |
| Keysight MSO-X 3104G | CH1 monitor output, CH2 DUT rail | Paired readings for the 1 V supply power |

MATLAB controls the generator and oscilloscope over VISA/SCPI. A Python helper streams the digital capture into the analysis workflow. The generator sets the ADC conversion rate. The analyzer runs at a higher rate to resolve transitions on the parallel interface.

1. **Set the stimulus.** Program the sine and clock, read back frequency, amplitude, offset, duty cycle and load, then allow the source to settle.
2. **Capture eleven channels.** Record D0–D8, EOC and CLK on a common time base. A 200 ms acquisition at 250 MS/s spans about 50 million logic samples. The saved trace stores timestamped state changes.
3. **Recover ADC words.** Use the falling edge of EOC during clock high to associate each conversion with its clock cycle. Read the bus at the configured offset. D0 contributes one count and D8 contributes 256 counts.
4. **Build the frequency axis.** The inverse mean interval between conversion markers gives the sample rate. The 2 kHz record yielded 2,000,016.16 samples/s. Dividing by 400,018 words gives approximately **5 Hz per FFT bin**.
5. **Save each run.** The controller stores instrument settings, measured fundamental, metrics and plots together. A frequency sweep appends one result per point and can resume from saved records.

### Inside the MATLAB sweep

The same loop handles a single tone or an array of requested frequencies. Each iteration saves the source readback alongside the decoded words, so a spectrum can be traced back to its stimulus. This excerpt comes from `silicon/bench/+lab3/run.m`.

```matlab
state = lab3.generator(v,c,tone,clock,first);
first = false;
save(fullfile(point,'stimulus.mat'),'state','target');
raw = acquireCsv(page,point,tone,clock/c.clockPerConversion,c);
[samples,d] = lab3.decode(raw,c);
writetable(samples,fullfile(point,'codes.csv'));
save(fullfile(point,'decode.mat'),'d');
```

### Measurement plan

| Test | Controlled conditions | Recorded result |
|---|---|---|
| Single-tone FFT | 2 kHz and 249 kHz at 2 MS/s, with 1 MS/s cross-checks | Output waveform, spectrum, harmonics and dynamic metrics |
| Input sweep | 2 MS/s, approximately −0.59 dBFS | 21 points from 1 to 100 kHz |
| Code density | 997.3 Hz sine at 2 MS/s | 512-bin histogram and local transition levels |
| Rail power | 137 Hz stimulus, grounded monitor reference | Five paired scope readings at each of 21 clock settings |

---

## Silicon Measurements

### Dynamic performance at 2 MS/s

Each near-full-scale record contains **400,018 conversions**. MATLAB removes the mean, applies a periodic four-term Blackman–Harris window and normalizes the one-sided spectrum by the window energy. For each tone it integrates the peak bin and four bins on either side. The analysis folds harmonics H2 through H10 into the first Nyquist band and counts overlapping bins once.

| Metric | 2 kHz input | 249 kHz input |
|---|---:|---:|
| Signal level | −0.091 dBFS | −0.100 dBFS |
| SNR | 50.55 dB | 50.73 dB |
| **SNDR** | **42.39 dB** | **41.99 dB** |
| SFDR | 45.49 dBc | 45.10 dBc |
| THD | −43.10 dBc (0.699%) | −42.61 dBc (0.740%) |
| **ENOB** | **6.75 bits** | **6.68 bits** |

SNR excludes resolved harmonics from the noise estimate. SNDR includes their power along with the noise. SFDR compares the fundamental with the largest spur. We calculate effective resolution as **ENOB = (SNDR in dB − 1.76) / 6.02**.

### 2 kHz input

![Measured 2 kHz waveform, full spectrum and low-frequency spectral detail](silicon/figures/tone-2k.png)

At 2 kHz, the fitted fundamental was 2,000.018 Hz. The strongest spur appeared at 3,999.85 Hz, identifying H2 as the component setting SFDR. H2 measured −45.49 dBc and H3 measured −51.57 dBc.

### 249 kHz input

![Measured 249 kHz waveform and spectra at 2 MS/s](silicon/figures/tone-249k.png)

**Why 249 kHz?** At exactly 250 kHz and 2 MS/s, the ideal waveform repeats every eight samples. The seventh harmonic aliases onto the fundamental and the eighth aliases to DC. Moving the tone to 249 kHz puts those components near 257 kHz and 8 kHz, where they can be measured separately.

The largest spur again tracked H2, now near 498 kHz. Resolved harmonics account for about **84.7%** of the combined noise and distortion power at 2 kHz and **86.6%** at 249 kHz. This explains the gap between SNR and SNDR across both measurements. The spectrum includes the source, board and converter.

### Input-frequency sweep

![Measured SNR, SNDR and SFDR for 21 input frequencies from 1 to 100 kHz](silicon/figures/sweep.png)

A separate 21-point logarithmic sweep used the AFG3022C at 2 MS/s. The measured fundamental stayed between −0.595 and −0.588 dBFS, giving nearly constant input level across the sweep.

| Quantity | Minimum | Maximum |
|---|---:|---:|
| SNR | 50.20 dB | 52.98 dB |
| SNDR | 41.63 dB | 42.02 dB |
| SFDR | 44.23 dBc | 44.81 dBc |

The SNDR spread was **0.395 dB** before rounding. At every frequency, the largest spur fell within one FFT bin of twice the fitted input frequency.

### Static linearity

A 997.3 Hz sine wave produced **400,018 samples spanning codes 19–498**. The sine spends more time near its peaks than at the center. We accounted for that distribution when converting bin counts into transition voltages.

![Code-density histogram and local endpoint-fit DNL and INL](silicon/figures/linearity.png)

1. Accumulate all 512 code counts and normalize the cumulative count through code k to obtain F(k).
2. Estimate the next transition in normalized units using **T(k + 1) = −cos(π F(k))**.
3. Join transitions T20 and T498 with an endpoint line. One local LSB equals (T498 − T20) / 478.
4. Compute DNL from each complete code width in local LSBs minus one. Compute INL from each transition’s deviation from the endpoint line in the same units.

| Result | Valid domain | Observed range |
|---|---|---|
| DNL | Complete widths of codes 20–497 | −1.00 to +3.06 LSB |
| INL | Transitions into codes 20–498 | −4.21 to +1.23 LSB |

The stimulus only partly covers the outer observed bins. The reported ranges therefore describe the interior of this record.

### Supply power

A Keysight 33532A stepped the nominal clock from 1 kHz to 10 MHz while the input stayed at 137 Hz. The MSO-X 3104G measured the current-monitor output on CH1 and the actual DUT supply voltage on CH2. The current monitor used a grounded reference and a sensitivity of 10,000 V/A.

![Measured power on the 1 V path versus nominal clock frequency](silicon/figures/power.png)

For each synchronized pair, we calculated **I = (Vsense − Vzero) / (10,000 V/A)** and **P = Vrail × I**. Averaging five power products at each setting gave 21 points from 105 pairs.

| Nominal clock | Mean DUT rail | Mean current | Mean 1 V path power |
|---|---:|---:|---:|
| 1 kHz | 0.99724 V | 152.644 µA | 152.24 µW |
| 1 MHz | 0.98230 V | 157.732 µA | 154.95 µW |
| 1.585 MHz | 0.98954 V | 163.586 µA | 161.89 µW |
| 2.512 MHz | 0.98588 V | 166.152 µA | 163.80 µW |
| 10 MHz | 0.96516 V | 184.054 µA | 177.65 µW |

The monitored path consumed **150.25–177.65 µW** across the sweep. The clock axis comes from generator readback. The digital captures establish conversion rates separately at 1 and 2 MS/s.

---

## Performance Summary

The 1 MS/s cross-checks give a second view of how the two test tones behaved when the conversion rate changed.

| Input | SNDR at 1 MS/s | SNDR at 2 MS/s | Change |
|---|---:|---:|---:|
| 2 kHz | 42.373 dB | 42.386 dB | +0.013 dB |
| 249 kHz | 41.896 dB | 41.991 dB | +0.095 dB |

Across these four measurements, SNDR changed by less than 0.1 dB when the sample rate doubled at either input frequency. At 2 MS/s, the frequency sweep also showed a consistent second harmonic across all 21 points.

Two distinctions matter when reading the [overview table](#specifications-and-results).

- **Spectrum.** The post-fill simulation gives 49.93 dB under the saved Cadence expression. The fabricated assembly delivered 50.55–50.73 dB SNR and 41.99–42.39 dB SNDR at the two test tones. The measurement masks are explicit, so the two measured metrics can be interpreted separately.
- **Power.** The simulated 260.7 µW is a core average. The bench sweep measures one 1 V path under varying clock conditions and excludes the 2.5 V supply. A direct efficiency comparison would require the same operating point and supply boundary.

[Back to overview](#project-overview)

---

## Tools Used

| Tool | Usage |
|---|---|
| **Cadence Virtuoso** | Schematic entry, custom analog layout |
| **Spectre / ADE L** | Transient, Transient Noise, and FFT spectrum simulation |
| **ADE XL** | Monte Carlo mismatch analysis |
| **Calibre** | DRC, LVS, xRC (R-C-CC extraction) |
| **Cadence Genus** | SAR controller synthesis |
| **Cadence Innovus** | Place-and-route for digital blocks |
| **Altium Designer and LTspice** | PCB implementation and front-end analysis |
| **MATLAB and VISA/SCPI** | Instrument setup, clock and tone sweeps, FFT, code density and rail power |
| **Python and DSLogic** | Logic acquisition, reference-board automation and independent numerical checks |

The repository contains project documentation, measured data and analysis code. Proprietary process files, foundry decks, complete design databases and raw bench archives are excluded.

## Project Guide

| Topic | Detailed documentation and files |
|---|---|
| IC design | [Conversion sequence and circuits](design.md) · [Layout and extraction](design.md#layout-methodology) · [Tape-out](design.md#top-level-tape-out) |
| Evaluation hardware | [Daughterboard, motherboard and signal path](silicon/hardware.md) · [Reference ADC tests](silicon/reference.md) |
| Bench automation | [Measurement procedure](silicon/acquisition.md) · [MATLAB and Python code](silicon/bench/README.md) · [Sweep controller](silicon/bench/+lab3/run.m) · [Reference-board code](silicon/reference-bench/README.md) |
| Results and reproduction | [Measurement report](silicon/results.md) · [Data index](silicon/replay.md#data-index) · [Offline replay](silicon/replay.md) |

Run `python silicon/verify.py` from the repository root with Python 3 and NumPy installed. The offline check decodes 1,024 captured words, recomputes both spectra and local linearity, checks sweep spur locations and reconstructs all 21 power averages.

## Team and Credits

**UC San Diego · ECE 266A and ECE 266B · Group 3**

**Huayu Zhang and Juntao Chen** designed the converter and evaluation platform together. Huayu Zhang also planned the pad ring, routed the seven-core top level and performed full-chip physical verification. Six other teams contributed the remaining ADC cores.
