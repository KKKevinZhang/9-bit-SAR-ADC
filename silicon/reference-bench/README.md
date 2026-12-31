# ECE 266B Lab 2 | Team 3

The Python scripts control the AFG and archive PLABS records. The MATLAB scripts read the archived ADC codes and compute spectra, sweep metrics, and sine-histogram INL/DNL. This submission copy uses the measurement scripts and MATLAB analysis routines from the lab run.

## Acquisition

Use Windows with the installed VISA runtime, Python with NumPy, and PLABS. Configure PLABS for 1 MSPS and 262,144 samples per record. Enable continuous capture before running the sweep. Run commands from the extracted package root.

```text
python sweep/lab2_afg_sweep.py --out "<new sweep folder>" --resource "<AFG VISA resource>"
python sweep/lab2_afg_sweep.py --out "<same sweep folder>" --resource "<AFG VISA resource>" --resume
python PSI_hist/collect_cache.py --out "<new PSI 2 kHz folder>" --target 49
python AFG_hist/collect_cache.py --out "<new AFG 2 kHz folder>" --target 49 --prefix AFG_2kHz --source-label "Tektronix AFG3022C" --skip-initial
```

The sweep programs the AFG and waits for a fresh PLABS record after settling at each frequency. The histogram collectors preserve records while PLABS acquires. Set the source before running a histogram collector. The scripts use the PLABS cache under Public Documents. Update the cache path if your PLABS installation writes elsewhere. For the AFG 20 kHz helper and the AFG query script, set the AFG_VISA_RESOURCE environment variable to the connected device. The sweep takes an explicit --resource argument.

## MATLAB R2023b

Set the current folder to the extracted package root. Pass the paths to your archived run directories. MATLAB writes results under each run directory, so use data copies to preserve previous output files.

```matlab
addpath(pwd, 'shared_matlab', 'sweep', 'AFG_hist', 'AFG_20k');
lab2_analyze_hist_collection(psi2kDir);
lab2_analyze_afg_collection(afg2kDir, psi2kDir);
lab2_process_automated_sweep(sweepDir, psi2kDir, afg2kDir);
lab2_analyze_afg_20k(afg20kDir);
```

The PSI and AFG comparison arguments to the sweep processor are optional. The sweep run requires settings.json, capture_log.csv, and the referenced binary records. The histogram runs require capture_log.csv and their binary records. The AFG single-point run reads AFG_20kHz.bin.

THD_pct is 100 times the square root of the H2–H5 power sum divided by the fundamental power. SNR and SNDR use dB, and SFDR uses dBc. THD and SNR are NaN when a harmonic overlaps the fundamental or the DC exclusion region. The 250 kHz record at 1 MSPS has this ambiguity.
