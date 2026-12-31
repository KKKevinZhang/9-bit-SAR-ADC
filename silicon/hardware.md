# From the seven-core die to the test board

[Project overview](../README.md) · [Reference measurements](reference.md) · [Measurement workflow](acquisition.md) · [Measured performance](results.md)

Each group needed a separate differential input, common mode and supply connection, while the class shared the digital pads. We used a removable wire-bonded daughterboard to fan out the die and a reusable four-layer motherboard for drive, power routing, core selection and digital buffering.

## Identifying the device under test

<p align="center">
<img src="figures/daughter.png" width="22%" alt="Daughterboard PCB">
<img src="figures/bonds.png" width="33%" alt="Bond-wire routing diagram">
<img src="figures/die.jpg" width="40%" alt="Microscope view after wire bonding">
</p>

*PCB layout, planned wire routes and assembled die. The same physical ordering connects the top-level floorplan to the jumper labels.*

| Core position, top to bottom | 1 | 2 | 3 | 4 | 5 | **6** | 7 |
|---|---|---|---|---|---|---|---|
| Design group | 8 | 7 | 23 | 22 | 10 | **3** | 5 |
| MUX[2:0] | 000 | 001 | 010 | 011 | 100 | **101** | 110 |

The MUX is zero-based. Position 6 therefore uses binary 5. MUX selection only routes digital outputs. The analog jumpers still have to connect the intended core. For Group 3, route VDD6, VCM6, 6+ and 6−, then set S2 high, S1 low and S0 high. Other cores can occupy the same die without sharing the selected input pair.

| Die pins | Function | What to check on the assembly |
|---|---|---|
| 31, 32, 33 | VCM6, INP6, INN6 | Common mode and both input legs |
| 34, 35, 36 | AVDDESD6, AVDD6, AVSS6 | ESD supply, selected analog supply and return |
| 45, 46, 47 | MUX0, MUX1, MUX2 | S0, S1, S2 in ascending bit order |
| 48 | EOC | Conversion marker for parallel data capture |
| 49 through 57 | D8 down to D0 | Reconcile die ordering with the analyzer harness |
| 58 | CLKIN | Monitor the applied clock as a separate logic channel |

The [59-pin map](data/pins.csv) lists the remaining cores, shared grounds and digital supplies. Board-header voltage levels apply at their designated interfaces. The 2.5 V output buffer supply does not define the nominal voltage of every die pin.

## Front end and power distribution

![Full board schematic with jumpers and test points](figures/schematic.png)

The schematic separates analog stimulus, core bias, driver power and digital readout. This made it possible to test the analog path before trusting ADC codes.

| Location | Function | Verification step |
|---|---|---|
| SMA5 and TP10 | AIN_RAW | Measure the sine amplitude at the loaded input |
| U4 and TP14 | LT6200 filter and AIN_Filtered | Measure filter response ahead of the driver |
| U1, TP12, TP13 | TPS60403 inverting charge pump and driver rails | Confirm driver supply under load |
| U3 and TP17 | LT1994 and VOCM_DRV | Verify the 0.5 V common-mode reference |
| TP15 and TP16 | ADC_P_BUS and ADC_N_BUS | Measure both legs and their differential swing |
| P1 and P2 | Per-core VDD and VCM selection | Set supply and bias for the selected analog path |
| SMA4 and TP6 | Clock with nominal 50 Ω termination | Verify frequency, high time and swing under load |
| U2 and J9 | SN74LVC827A and D_OUT | Identify the nine-bit bus and conversion marker |

### Filter design and its limits

The LT6200 stage implements a second-order unity-gain Sallen–Key low-pass response. The design calculation uses R1 = R2 = 1 kΩ, C1 = 20 pF and C2 = 40 pF. With the small capacitor in the grounded branch, the ideal pole frequency is 1/(2π√(R1 R2 C1 C2)) ≈ 5.63 MHz and Q = √(R1 R2 C1 C2)/(C1(R1 + R2)) ≈ 0.707. These are nominal design values. The schematic lists a 39 pF part for the nominal 40 pF branch.

The design review reported LTspice results of −3.4 dB at 5 MHz and −35.1 dB at 50 MHz. Those are circuit simulation points. A 5.6 MHz pole pair is much wider than the 1 MHz Nyquist band of the 2 MS/s bench runs. At that clock the filter alone cannot guarantee adequate rejection of broadband out-of-band content. The reported experiments used controlled single-tone stimulation.

### Differential swing and the sampling load

The LT1994 drives opposite-polarity legs around a nominal 0.5 V. The series resistors and differential capacitor at its output isolate the driver from the switched load and provide a local charge reservoir. Larger capacitance helps absorb sampling transients but increases the settling burden on the driver. Measure settling at the bus under clocked operation before inferring it from the low-frequency gain.

For two scope traces P and N compute **Vdiff = P − N** and **Vcm = (P + N)/2**. Ideally each leg swings from 0 to 1 V in opposite phase, giving 2 Vpp differentially. Dividing that span by 512 gives 3.90625 mV per ideal code. A clean differential trace can coexist with a shifted common mode. Inspect both quantities before adjusting the generator.

### Supplies and measurement access

The board distributes external 1 V, 0.5 V and 2.5 V rails. The negative driver supply comes from a TPS60403 charge pump. The analog and digital ground regions meet through FB1. Supply links permit selected branches to be opened for current measurements. The [reported power](results.md#rail-power) is bounded by the actual monitored 1 V path. The board also powers the driver and output buffer.

## PCB implementation

The motherboard uses a 62 mil FR-4 stackup with 1 oz copper. The outer layers carry routing and components. The inner layers provide ground and power copper. The layout report quotes a representative digital output length of about 690 mil (17.5 mm) and width of about 17.6 mil (0.447 mm). These dimensions describe this stackup. Nominal 50 Ω routing, series damping and length matching were intended to limit reflections and inter-bit skew into the measurement load.

| Top signal layer | Internal ground |
|---|---|
| ![Top](figures/top.png) | ![Ground](figures/ground.png) |
| **Internal power** | **Bottom signal layer** |
| ![Supplies](figures/power-plane.png) | ![Bottom](figures/bottom.png) |
| **Assembled design, front** | **Back** |
| ![Front](figures/board-front.png) | ![Back](figures/board-back.png) |

The design review included daughterboard and motherboard DRC and a bond-map review. The [measurement workflow](acquisition.md) connects the board interfaces to the generator, analyzer and scope.
