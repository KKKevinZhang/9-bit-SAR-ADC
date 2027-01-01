# SAR ADC circuit design and physical implementation

[Project overview](README.md) · [Evaluation hardware](silicon/hardware.md) · [Measured results](silicon/results.md)

## Architecture

This design employs a **differential charge-redistribution SAR** architecture. The system block diagram below illustrates the complete signal chain, including the capacitive DAC (CDAC) arrays, dynamic comparator, SAR control logic, and the top-level output multiplexer.

<p align="center">
  <img src="images/architecture_diagram.png" alt="Differential SAR signal path and control loop">
</p>

### Operational Workflow

Each conversion samples a differential voltage and then makes nine binary decisions using the charge stored in the two capacitor arrays.

1. **Sampling Phase** — The differential analog input signals ($V_{ip}$ and $V_{in}$) are sampled onto the bottom plates of the CDAC arrays. Simultaneously, the top plates (directly connected to the comparator's inputs) are biased to a stable common-mode voltage ($V_{cm}$). This bottom-plate sampling technique effectively minimizes charge injection and clock feedthrough.
2. **Hold Phase** — The switches connecting the top plates to $V_{cm}$ are opened, leaving the top plates floating and trapping the sampled charge. The bottom plates are then switched, causing the voltage at the floating top plates to shift in proportion to the sampled differential input.
3. **Bit-Cycling (Binary Search)** — The SAR logic performs a step-by-step binary search from the Most Significant Bit (MSB) down to the Least Significant Bit (LSB). Each internal decision cycle has three steps.
    * **Comparison** — The dynamic comparator evaluates the polarity of the differential residue voltage at the top plates.
    * **Logic Update** — Based on the comparator's decision (1 or 0), the SAR controller latches the current bit and updates the bottom-plate connection of the corresponding capacitor, switching it to either $V_{ref}$ or Ground.
    * **Charge Redistribution** — This switching action redistributes the charge across the capacitor array, effectively subtracting (or adding) a binary-weighted reference voltage. This feedback loop forces the differential residue voltage at the comparator inputs to rapidly converge toward zero.
4. **Parallel readout** — After completing the 9 comparison cycles, the final 9-bit digital word is locked in the SAR register. Ten parallel MUX paths route nine bits and EOC from the selected core to the shared pads. The external sampling clock sets conversion cadence. Internal SAR trials execute within that conversion interval.

---

## Block-level design

### Capacitive DAC (CDAC)

Each differential half uses a **binary-weighted MOM capacitor array** with a **5 fF unit capacitor**. At a binary carry the newly selected weight must exceed the sum of the lower weights by one ideal step. Small relative errors in a large element can therefore produce a large local width error.

**Layout approach.** Symmetric column placement simplifies upper-metal routing. The electrical comparison uses effective capacitance including coupling, since equal unit counts can still leave unequal binary weights.

**Matching techniques**

- **Dummy Capacitor Ring** — Extensive dummy capacitors were placed around the outermost boundaries and above LSBs (e.g., bit 0 to 5) to mitigate edge effects.
- **Parasitic Balancing** — Horizontal M2 wires connecting top nodes were routed *above* dummy devices, while bottom node wires were routed *below*, explicitly matching the coupling capacitance (CC).
- **Extracted matching target and result** — Across all binary-weighted caps, the reported extracted mismatch magnitude was **below 0.2%**. The figure compares extracted layout values. Statistical yield requires a separate analysis.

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

- **Interdigitation** — Adopted **ABBA and BAAB patterns** for the differential input pair (W=2µm, fingers=2, m=4) to cancel linear process gradients.
- **Dummy Devices** — Identically sized dummy devices (W=2µm) were placed on the outer edges of the active fingers to maintain identical physical stress environments.
- **Custom Parasitic Tuning** — Extended the M2 routing of the FP node perpendicular to the guard ring, and the FN node parallel to the guard ring, to balance the parasitic Capacitance (C) and Coupling Capacitance (CC) to ground.

**Simulation**

The project reports the following offset means and propagation delays after extraction. An offset mean describes systematic shift across the simulated population. A yield estimate also needs its distribution and a defined decision criterion.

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

### SAR controller and MUX

The digital SAR controller implements the binary search algorithm, generating the CDAC switching sequence and capturing the comparator output at each bit cycle.

- **Design Flow** — The RTL was written in Verilog, synthesized using **Cadence Genus**, and place-and-routed in **Cadence Innovus**.

**30-MUX Output Stage** — To support the 7-ADC top-level tape-out, a custom multiplexing stage was designed.

- For each of the 10 output bits (9 data bits + 1 EOC), a cascade of two 4-to-1 MUXes and one 2-to-1 MUX was implemented, resulting in a total of 30 multiplexers to route the selected ADC data to the shared pad ring.
- For signal routing, Metal 6 (M6) was primarily used for horizontal interconnects, while Metals 5 and 7 (M5 and M7) were mainly used for vertical routing.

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

## Verification and simulation

Full **R-C-CC** extraction was performed using Calibre xRC prior to post-layout simulations.

- **Post-fill simulation.** The extracted Cadence result is **49.93 dB**. Simulated average core power was **260.7 µW** in the design report. The saved expression below is labeled `spectrum_snr`. The design report also uses SNDR in its discussion. Without the calculator setup, harmonic exclusion cannot be confirmed. This value is kept separate from the measured SNDR.
- **DRC and LVS.** Top-level verification included LVS, antenna fixes using metal bridges, and a separate density review of M8 and M9. The project report lists density exceptions for waiver review.

<p align="center">
  <img src="images/fft_spectrum.png" alt="Post-fill Cadence spectrum">
</p>

---

### Post-fill verification

We compared the effective bit weights of the two arrays after parasitic extraction, balanced selected routes and evaluated the filled layout with the corner decoupling capacitors in place. The full-chip review covered the pad frame, output MUX, supply connections and metal density.

## Top-level tape-out

The shared die integrates seven independently designed ADCs. The [board interface](silicon/hardware.md#identifying-the-device-under-test) maps each core to its analog pins and digital selection code.

**Huayu Zhang · top-level integration contributions**

- **Top-Level Layout (Solo-Routed)** — Independently executed the full-chip layout integration. Arranged the 7 SAR ADC blocks vertically, strategically rotating the largest blocks (Groups 8 and 5) to the top and bottom to utilize available pin locations. Positioned the smallest block (Group 22) in the center to allocate sufficient space for the MUX circuitry and signal routing.
- **Pad Ring Planning** — Architected the I/O pad ring, placing analog input, power supply, and ground pads on the left, top, and bottom sides, while centralizing digital IO pads on the right side. Maintained a strict 90 µm center-to-center spacing between adjacent pads.
- **DRC/LVS & Density Verification** — Independently ran full-chip DRC and LVS and addressed routing violations. Executed metal dummy fill scripts on all metal layers (M1-M9, AP) to satisfy strict foundry density rules, and documented the M8 and M9 density exceptions for waiver review.
- **Collaborative Design** — Participated in global power delivery network planning, placing decoupling capacitors (DCAPs) in four large empty corners to stabilize the VDD/VSS network.

<p align="center">
  <img src="images/top_level_chip.png" alt="Seven-core die floorplan and shared pad ring">

  <img src="images/density_verification.png" alt="Full-chip metal density checks">
</p>

---

## Design and measurement tools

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
