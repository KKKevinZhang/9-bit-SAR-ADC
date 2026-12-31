"""Offline cross-check of archived results. Only NumPy and the standard library are used."""
from pathlib import Path
import csv
import numpy as np

DATA = Path(__file__).resolve().parent / "data"


def rows(name):
    with (DATA / (name + ".csv")).open(newline="", encoding="utf-8") as stream:
        return list(csv.DictReader(stream))


def check(condition, description):
    if not condition:
        raise ValueError(description)


def codes(name):
    return np.loadtxt(DATA / (name + "_codes.csv.gz"), dtype=int, skiprows=1)


def read_logic(path, delay_ns):
    """Read a 250 MHz change-only CSV. The last state persists to the next change."""
    arr = np.loadtxt(path, delimiter=",", skiprows=4)
    tick = np.rint(arr[:, 0] * 250e6).astype(np.int64)
    bits = arr[:, 1:].astype(int)
    check(np.all(np.diff(tick) > 0) and np.isin(bits, [0, 1]).all(), "Bad waveform")
    bus = bits[:, :9] @ (1 << np.arange(9))
    eoc, clk = bits[:, 9], bits[:, 10]
    edge = lambda sig, sign: np.flatnonzero(np.diff(sig) == sign) + 1
    rise, fall, cr = edge(eoc, 1), edge(eoc, -1), edge(clk, 1)
    fall = fall[(clk[fall] == 1) & (fall >= max(rise[0], cr[0]))]
    width = tick[fall] - tick[rise[np.searchsorted(rise, fall) - 1]]
    keep = width >= 3
    q = fall[keep]
    cycle = np.searchsorted(cr, q, side="right") - 1
    check(np.all(np.diff(cycle) == 1), "Missing or duplicate interior EOC")
    check(delay_ns % 4 == 0 and delay_ns < 0 and min(width[keep])*4 >= -delay_ns, "Read outside EOC")
    idx = np.searchsorted(tick, tick[q] + delay_ns//4, side="right") - 1
    return bus[idx]


def dynamic(name):
    r = rows(name)[0]
    x = codes(name)
    n = int(r["N"])
    check(len(x) == n and n % 2 == 0, name + " record length")
    fs = float(r["Fs_Sps"])
    a = 2*np.pi*np.arange(n)/n
    w = .35875 - .48829*np.cos(a) + .14128*np.cos(2*a) - .01168*np.cos(3*a)
    p = abs(np.fft.rfft((x-x.mean())*w))**2/(n*(w@w))
    p[1:-1] *= 2
    k = 5 + p[5:].argmax()
    l, m, h = np.log(p[k-1:k+2])
    fin = (k + .5*(l-h)/(l-2*m+h))*fs/n
    b = np.arange(len(p))
    signal = abs(b-k) <= 4
    rest = (b > 4) & ~signal
    dist = np.zeros_like(signal)
    for j in range(2, 11):
        folded = abs((fin*j + fs/2) % fs - fs/2)
        band = abs(b-round(folded*n/fs)) <= 4
        check(np.all(rest[band]), "Unresolved harmonic")
        dist |= band
    ps = p[signal].sum()
    spur = p*rest
    peaks = (spur >= np.r_[0, spur[:-1]]) & (spur >= np.r_[spur[1:], 0]) & rest
    strongest = np.convolve(spur, np.ones(9), "same")[peaks].max()
    db = lambda ratio: 10*np.log10(ratio)
    sndr = db(ps/p[rest].sum())
    values = dict(SNR_dB=db(ps/p[rest & ~dist].sum()), SNDR_dB=sndr,
                  THD_dBc=db(p[dist].sum()/ps), SFDR_dBc=db(ps/strongest),
                  ENOB_bits=(sndr-1.76)/6.02, Fundamental_Hz=fin)
    for key, value in values.items():
        np.testing.assert_allclose(value, float(r[key]), rtol=0, atol=1e-6)
    print(name, "SNDR %.5f dB, ENOB %.4f" % (sndr, values["ENOB_bits"]))


def linearity():
    hist = np.bincount(codes("static"), minlength=512)
    a, b = np.flatnonzero(hist)[[0, -1]]
    t = -np.cos(np.pi*hist.cumsum()[a:b]/hist.sum())
    step = (t[-1]-t[0])/(len(t)-1)
    tab = np.genfromtxt(DATA/"static_linearity.csv", delimiter=",", skip_header=1)
    np.testing.assert_array_equal(hist, tab[:, 1])
    np.testing.assert_allclose(np.diff(t)/step-1, tab[a+1:b, 2], atol=1e-9)
    np.testing.assert_allclose((t-t[0])/step-np.arange(len(t)), tab[a+1:b+1, 3], atol=1e-9)
    print("Observed range", a, b, "samples", hist.sum())


def main():
    ref = read_logic(DATA/"logic_excerpt.csv", -40)
    check(len(ref) == 1024, "Logic record length")
    np.testing.assert_array_equal(ref, codes("2k")[:len(ref)])
    print("2 kHz logic capture matched", len(ref), "archived words")
    for name in ("2k", "249k"):
        dynamic(name)
    linearity()
    sweep, power = rows("sweep"), rows("power")
    check(len(sweep) == len(power) == 21, "Sweep length")
    for r in sweep:
        check(abs(float(r["Spur_Hz"])-2*float(r["Fundamental_Hz"])) <= float(r["Bin_Hz"]), "Spur location")
    monitor = rows("monitor")
    for j, r in enumerate(power, 1):
        readings = [v for v in monitor if int(v["Point"]) == j]
        check(len(readings) == 5, "Missing scope acquisitions")
        z, k = float(r["Zero_V"]), float(r["Sensitivity_V_per_A"])
        samples = [(float(v["Sense_V"])-z)*float(v["DutRail_V"])/k for v in readings]
        np.testing.assert_allclose(samples, [float(v["Power_W"]) for v in readings], atol=1e-12)
        np.testing.assert_allclose(np.mean(samples), float(r["Measured1VRail_W"]), atol=1e-12)
    print("PASS: logic excerpt, two spectra, local linearity, sweep spur locations and rail power.")


if __name__ == "__main__":
    main()
