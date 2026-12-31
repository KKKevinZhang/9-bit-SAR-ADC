from pathlib import Path
import argparse, csv, hashlib, json, math, time, ctypes
from ctypes import wintypes
from datetime import datetime, timezone
import numpy as np

p=argparse.ArgumentParser()
p.add_argument('--out',required=True)
p.add_argument('--target',type=int,default=64)
p.add_argument('--timeout',type=float,default=600)
p.add_argument('--prefix',default='TI_PSI_2kHz')
p.add_argument('--source-label',default='TI PSI per user; source settings need separate confirmation')
p.add_argument('--skip-initial',action='store_true')
args=p.parse_args()
assert args.prefix and all(ch.isalnum() or ch in '_-' for ch in args.prefix),'Unsafe file prefix'
source=Path(r'C:\Users\Public\Documents\Texas Instruments\Plabs-SAR-EVM\Device Files\ADS8860\Formatted Rx Data\Formatted Data RX File_0.bin')
out=Path(args.out); out.mkdir(parents=True,exist_ok=True)
N=262144; fs=1e6; vref=5.0
fields=['record','file','source_mtime_utc','saved_utc','sha256','bytes','samples',
        'frequency_hz','min_code','max_code','mean_volts','sine_vpp','rail_hits']
seen=set(); rows=[]; hist=np.zeros(65536,dtype=np.int64)
log=out/'capture_log.csv'
if log.exists():
    with log.open(newline='',encoding='utf-8') as f: rows=list(csv.DictReader(f))
    for row in rows:
        b=(out/row['file']).read_bytes()
        assert hashlib.sha256(b).hexdigest()==row['sha256']
        seen.add(row['sha256'])
        x=np.frombuffer(b,dtype='<u2').reshape(-1,4)[:,0]
        hist+=np.bincount(x,minlength=65536)
else:
    with log.open('x',newline='',encoding='utf-8') as f: csv.DictWriter(f,fieldnames=fields).writeheader()
window=np.kaiser(N,18)
kernel=ctypes.WinDLL('kernel32',use_last_error=True)
kernel.CreateFileW.argtypes=[wintypes.LPCWSTR,wintypes.DWORD,wintypes.DWORD,ctypes.c_void_p,wintypes.DWORD,wintypes.DWORD,wintypes.HANDLE]
kernel.CreateFileW.restype=wintypes.HANDLE
kernel.ReadFile.argtypes=[wintypes.HANDLE,ctypes.c_void_p,wintypes.DWORD,ctypes.POINTER(wintypes.DWORD),ctypes.c_void_p]
kernel.ReadFile.restype=wintypes.BOOL
kernel.CloseHandle.argtypes=[wintypes.HANDLE]
kernel.CloseHandle.restype=wintypes.BOOL
def shared_read(path):
    # FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE: the producer
    # must be free to delete/recreate its cache while this handle is open.
    handle=kernel.CreateFileW(str(path),0x80000000,0x1|0x2|0x4,None,3,0x80,None)
    if handle==ctypes.c_void_p(-1).value:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        buf=ctypes.create_string_buffer(N*8+1)
        got=wintypes.DWORD()
        if not kernel.ReadFile(handle,buf,len(buf),ctypes.byref(got),None):
            raise ctypes.WinError(ctypes.get_last_error())
        return buf.raw[:got.value]
    finally:
        kernel.CloseHandle(handle)
settings=dict(source=str(source),source_label=args.source_label,
    fs_hz=fs,reference_conversion_volts=vref,samples_per_record=N,
    format='little-endian uint16 code followed by three zero uint16 words',
    target_records=args.target,source_read_sharing='FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE',notes='Unique completed cache snapshots, not repeated copies. Capture time gaps are allowed. No UI or signal-source control in this program.')
(out/'collection_settings.json').write_text(json.dumps(settings,indent=2),encoding='utf-8')
started=time.monotonic(); last_change=time.monotonic(); skipped=0; last_saved_stat=None
if args.skip_initial and not rows:
    try:
        baseline=source.stat()
        last_saved_stat=(baseline.st_size,baseline.st_mtime_ns)
    except OSError:
        pass
def status(state,message=''):
    used=np.flatnonzero(hist)
    lo=int(used[0]) if used.size else None; hi=int(used[-1]) if used.size else None
    d=dict(state=state,message=message,records=len(rows),target_records=args.target,
           total_samples=int(hist.sum()),distinct_sha256=len(seen),min_code=lo,max_code=hi,
           zero_count_codes_inside_range=int(np.sum(hist[lo:hi+1]==0)) if used.size else None,
           updated_utc=datetime.now(timezone.utc).isoformat())
    (out/'status.json').write_text(json.dumps(d,indent=2),encoding='utf-8')
    np.savez(out/'histogram_counts.npz',counts=hist)
status('collecting')
print(f'COLLECTOR_READY {out} existing={len(rows)} target={args.target}',flush=True)
while len(rows)<args.target and time.monotonic()-started<args.timeout:
    try:
        s1=source.stat()
        if s1.st_size!=N*8: time.sleep(.004); continue
        if last_saved_stat==(s1.st_size,s1.st_mtime_ns): time.sleep(.004); continue
        b1=shared_read(source); s2=source.stat()
        if len(b1)!=N*8: continue
        if (s1.st_size,s1.st_mtime_ns)!=(s2.st_size,s2.st_mtime_ns): continue
        digest=hashlib.sha256(b1).hexdigest()
        if digest in seen:
            last_saved_stat=(s2.st_size,s2.st_mtime_ns)
            time.sleep(.006); continue
        time.sleep(.006)
        b2=shared_read(source); s3=source.stat()
        if b1!=b2 or (s2.st_size,s2.st_mtime_ns)!=(s3.st_size,s3.st_mtime_ns): continue
        a=np.frombuffer(b1,dtype='<u2').reshape(-1,4)
        if not np.all(a[:,1:]==0): time.sleep(.004); continue
        x=a[:,0]; v=x.astype(float)*vref/65536
        y=np.abs(np.fft.rfft((v-v.mean())*window))**2
        k=int(np.argmax(y[9:])+9)
        z=np.log(np.maximum(y[k-1:k+2],np.finfo(float).tiny))
        delta=float(np.clip(.5*(z[0]-z[2])/(z[0]-2*z[1]+z[2]),-.5,.5))
        freq=(k+delta)*fs/N
        vpp=2*math.sqrt(2)*float(v.std())
        if not 1990<freq<2010:
            status('settings_changed',f'Unexpected tone {freq:.4f} Hz; collector stopped to avoid mixing settings.')
            print(f'STOP_UNEXPECTED_FREQUENCY {freq}',flush=True); break
        if rows and (abs(vpp-float(rows[0]['sine_vpp']))>.025 or abs(v.mean()-float(rows[0]['mean_volts']))>.025):
            status('settings_changed','Amplitude or offset changed; collector stopped to avoid mixing settings.')
            print('STOP_AMPLITUDE_OR_OFFSET_CHANGED',flush=True); break
        i=len(rows)+1; name=f'{args.prefix}_hist_{i:03d}.bin'
        with (out/name).open('xb') as f: f.write(b1)
        assert hashlib.sha256((out/name).read_bytes()).hexdigest()==digest
        row=dict(record=i,file=name,source_mtime_utc=datetime.fromtimestamp(s3.st_mtime,timezone.utc).isoformat(),
            saved_utc=datetime.now(timezone.utc).isoformat(),sha256=digest,bytes=len(b1),samples=N,
            frequency_hz=freq,min_code=int(x.min()),max_code=int(x.max()),mean_volts=float(v.mean()),
            sine_vpp=vpp,rail_hits=int(np.sum((x==0)|(x==65535))))
        with log.open('a',newline='',encoding='utf-8') as f: csv.DictWriter(f,fieldnames=fields).writerow(row)
        rows.append(row); seen.add(digest); hist+=np.bincount(x,minlength=65536)
        last_saved_stat=(s3.st_size,s3.st_mtime_ns)
        status('complete' if len(rows)>=args.target else 'collecting')
        print(f'SAVED {i}/{args.target} frequency={freq:.4f}Hz vpp={vpp:.5f}V unique={len(seen)}',flush=True)
        last_change=time.monotonic()
    except (OSError,ValueError) as e:
        skipped+=1
        if skipped%10000==0: print(f'RETRY {type(e).__name__}: {e}',flush=True)
        time.sleep(.004)
else:
    status('complete' if len(rows)>=args.target else 'timed_out', 'Collection target reached.' if len(rows)>=args.target else 'No more completed records received before timeout; all saved records retained.')
print(f'COLLECTOR_EXIT saved={len(rows)} unique={len(seen)} samples={int(hist.sum())}',flush=True)
