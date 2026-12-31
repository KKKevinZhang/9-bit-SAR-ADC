from pathlib import Path
from datetime import datetime,timezone
from ctypes import wintypes
import argparse,ctypes,csv,hashlib,json,math,time,traceback
import numpy as np

def utc(): return datetime.now(timezone.utc).isoformat()
def json_write(path,value): path.write_text(json.dumps(value,indent=2),encoding='utf-8')

class VisaAFG:
    def __init__(self,resource,log):
        self.v=ctypes.WinDLL(r'C:\Windows\System32\visa64.dll'); self.log=log;self.resource=resource
        U=ctypes.c_uint32; S=ctypes.c_int32; self.U=U
        self.v.viOpenDefaultRM.argtypes=[ctypes.POINTER(U)];self.v.viOpenDefaultRM.restype=S
        self.v.viOpen.argtypes=[U,ctypes.c_char_p,U,U,ctypes.POINTER(U)];self.v.viOpen.restype=S
        self.v.viSetAttribute.argtypes=[U,U,ctypes.c_size_t];self.v.viSetAttribute.restype=S
        self.v.viWrite.argtypes=[U,ctypes.c_void_p,U,ctypes.POINTER(U)];self.v.viWrite.restype=S
        self.v.viRead.argtypes=[U,ctypes.c_void_p,U,ctypes.POINTER(U)];self.v.viRead.restype=S
        self.v.viClose.argtypes=[U];self.v.viClose.restype=S
        self.v.viClear.argtypes=[U];self.v.viClear.restype=S
        self.rm=U();self.session=U()
        self.open()
    def open(self):
        self.check(self.v.viOpenDefaultRM(ctypes.byref(self.rm)),'open resource manager')
        self.check(self.v.viOpen(self.rm,self.resource.encode(),0,10000,ctypes.byref(self.session)),'open AFG')
        self.check(self.v.viSetAttribute(self.session,0x3FFF001A,5000),'communication timeout')
    def check(self,s,op):
        if s<0:raise RuntimeError(f'{op}: VISA 0x{s&0xffffffff:08X}')
    def trace(self,direction,text):
        with self.log.open('a',newline='',encoding='utf-8') as f:csv.writer(f).writerow([utc(),direction,text])
    def raw_write(self,command):
        b=(command+'\n').encode();n=self.U()
        self.check(self.v.viWrite(self.session,b,len(b),ctypes.byref(n)),command)
        self.trace('TX',command)
    def recover(self,error):
        self.trace('RECOVERY',str(error));self.close();time.sleep(1)
        self.open()
        # VISA device clear resets transport queues, not generator settings.
        self.check(self.v.viClear(self.session),'clear stale communication queues')
        self.trace('RECOVERY','USB VISA session reopened; transport queues cleared')
        print('USB_SESSION_RECOVERED',flush=True)
    def write(self,command):
        for attempt in range(3):
            try:self.raw_write(command);return
            except RuntimeError as e:
                if attempt==2:raise
                self.recover(e)
    def query(self,command):
        for attempt in range(3):
            try:
                self.raw_write(command);buf=ctypes.create_string_buffer(4096);n=self.U()
                self.check(self.v.viRead(self.session,buf,len(buf),ctypes.byref(n)),command)
                reply=buf.raw[:n.value].decode('ascii').strip();self.trace('RX',reply);return reply
            except RuntimeError as e:
                if attempt==2:raise
                self.recover(e)
    def command(self,command):
        self.write(command);reply=self.query('SYST:ERR:NEXT?')
        if int(reply.split(',')[0])!=0:raise RuntimeError(f'{command} -> {reply}')
    def read_settings(self):
        commands=dict(identity='*IDN?',output1='OUTP1:STAT?',loadOhms='OUTP1:IMP?',shape='SOUR1:FUNC:SHAP?',
            frequencyHz='SOUR1:FREQ:FIX?',frequencyMode='SOUR1:FREQ:MODE?',voltageUnit='SOUR1:VOLT:UNIT?',
            amplitude='SOUR1:VOLT:LEV:IMM:AMPL?',offsetV='SOUR1:VOLT:LEV:IMM:OFFS?',
            burst='SOUR1:BURS:STAT?',AM='SOUR1:AM:STAT?',FM='SOUR1:FM:STAT?',PM='SOUR1:PM:STAT?',FSK='SOUR1:FSK:STAT?')
        return {key:self.query(value) for key,value in commands.items()}
    def close(self):
        if self.session.value:self.v.viClose(self.session);self.session=self.U()
        if self.rm.value:self.v.viClose(self.rm);self.rm=self.U()

class CacheReader:
    def __init__(self,path,fs=1e6,N=262144,vref=5):
        self.path=Path(path);self.fs=fs;self.N=N;self.vref=vref;self.window=np.kaiser(N,18)
        self.k=ctypes.WinDLL('kernel32',use_last_error=True)
        self.k.CreateFileW.argtypes=[wintypes.LPCWSTR,wintypes.DWORD,wintypes.DWORD,ctypes.c_void_p,wintypes.DWORD,wintypes.DWORD,wintypes.HANDLE]
        self.k.CreateFileW.restype=wintypes.HANDLE
        self.k.ReadFile.argtypes=[wintypes.HANDLE,ctypes.c_void_p,wintypes.DWORD,ctypes.POINTER(wintypes.DWORD),ctypes.c_void_p]
        self.k.ReadFile.restype=wintypes.BOOL
        self.k.CloseHandle.argtypes=[wintypes.HANDLE]
    def read(self):
        # All three share flags are necessary: PLABS deletes/recreates this file.
        h=self.k.CreateFileW(str(self.path),0x80000000,7,None,3,0x80,None)
        if h==ctypes.c_void_p(-1).value:raise ctypes.WinError(ctypes.get_last_error())
        try:
            b=ctypes.create_string_buffer(self.N*8+1);n=wintypes.DWORD()
            if not self.k.ReadFile(h,b,len(b),ctypes.byref(n),None):raise ctypes.WinError(ctypes.get_last_error())
            return b.raw[:n.value]
        finally:self.k.CloseHandle(h)
    def describe(self,b):
        assert len(b)==self.N*8
        a=np.frombuffer(b,dtype='<u2').reshape(-1,4)
        assert np.all(a[:,1:]==0),'Nonzero padding'
        x=a[:,0];v=x.astype(float)*self.vref/65536
        Y=np.abs(np.fft.rfft((v-v.mean())*self.window))**2
        k=int(np.argmax(Y[9:])+9);delta=0.
        if 0<k<len(Y)-1:
            z=np.log(np.maximum(Y[k-1:k+2],np.finfo(float).tiny))
            delta=float(np.clip(.5*(z[0]-z[2])/(z[0]-2*z[1]+z[2]),-.5,.5))
        return dict(measuredHz=(k+delta)*self.fs/self.N,minCode=int(x.min()),maxCode=int(x.max()),
            minV=float(v.min()),maxV=float(v.max()),meanV=float(v.mean()),
            sineVpp=2*math.sqrt(2)*float(v.std()),railHits=int(np.sum((x==0)|(x==65535))))
    def wait_record(self,expected,not_before_ns,seen,status,timeout=120):
        started=time.monotonic();last_warning=started;last_checked=None;reason='no complete new file'
        while time.monotonic()-started<timeout:
            try:
                s1=self.path.stat();key=(s1.st_size,s1.st_mtime_ns)
                if s1.st_size!=self.N*8 or s1.st_mtime_ns<not_before_ns or key==last_checked:
                    time.sleep(.004);continue
                b=self.read();s2=self.path.stat()
                if len(b)!=self.N*8 or key!=(s2.st_size,s2.st_mtime_ns):continue
                time.sleep(.006)
                b2=self.read();s3=self.path.stat()
                if b!=b2 or key!=(s3.st_size,s3.st_mtime_ns):continue
                last_checked=key;digest=hashlib.sha256(b).hexdigest()
                if digest in seen:reason='duplicate content';continue
                r=self.describe(b)
                tolerance=max(2*self.fs/self.N,1e-4*expected)
                if abs(r['measuredHz']-expected)>tolerance:
                    reason=f'tone {r["measuredHz"]:.4f} Hz does not match {expected:.4f} Hz';continue
                r.update(sha256=digest,bytes=len(b),samples=self.N,
                    sourceMtimeUtc=datetime.fromtimestamp(s3.st_mtime,timezone.utc).isoformat())
                return b,r
            except (OSError,ValueError,AssertionError) as e:
                reason=str(e);time.sleep(.004)
            finally:
                if time.monotonic()-last_warning>20:
                    print(f'WAITING_FOR_PLABS expected={expected:.6f}Hz reason={reason}',flush=True)
                    status('waiting_for_capture',reason);last_warning=time.monotonic()
        raise TimeoutError(f'No fresh completed {expected:.6f} Hz record: {reason}')

def grid():
    regular=100*np.power(10.,np.arange(34)/10.)
    return sorted(set([float(x) for x in regular]+[20000.,249000.,250000.]))

def main():
    p=argparse.ArgumentParser();p.add_argument('--out',required=True);p.add_argument('--resume',action='store_true')
    p.add_argument('--resource',required=True);p.add_argument('--settle',type=float,default=10)
    args=p.parse_args();out=Path(args.out);out.mkdir(parents=True,exist_ok=True)
    settings_path=out/'settings.json';log=out/'capture_log.csv';rows=[];seen=set();frequencies=grid()
    assert len(frequencies)==37 and frequencies[0]==100 and frequencies[-1]==250000
    assert args.settle>=10,'Keep the initial conservative 10-second settling time.'
    if settings_path.exists() and not args.resume:raise RuntimeError('Run directory already initialized; use a new directory or --resume.')
    fields=['index','file','requestedHz','generatorReadbackHz','amplitudeVpp','offsetV','measuredHz','minCode','maxCode',
        'minV','maxV','meanV','sineVpp','railHits','sha256','bytes','samples','sourceMtimeUtc',
        'commandUtc','settledUtc','savedUtc','supplemental']
    if args.resume and log.exists():
        with log.open(newline='',encoding='utf-8') as f:rows=list(csv.DictReader(f))
        for row in rows:
            assert hashlib.sha256((out/row['file']).read_bytes()).hexdigest()==row['sha256']
            seen.add(row['sha256'])
    elif not log.exists():
        with log.open('x',newline='',encoding='utf-8') as f:csv.DictWriter(f,fieldnames=fields).writeheader()
    completed={float(row['requestedHz']) for row in rows}
    current=0.;status=lambda state,message='':json_write(out/'run_status.json',dict(state=state,message=message,
        completed=len(rows),total=len(frequencies),currentFrequencyHz=current,updatedUtc=utc()))
    trace=out/'scpi_log.csv'
    if not trace.exists():trace.write_text('utc,direction,text\n',encoding='utf-8')
    afg=VisaAFG(args.resource,trace);settings=None;initial=None
    try:
        initial=afg.read_settings();json_write(out/'instrument_before_this_session.json',initial)
        assert 'AFG3022C' in initial['identity'].upper()
        if args.resume:
            settings=json.loads(settings_path.read_text());amplitude=float(settings['amplitudeVpp']);offset=float(settings['offsetV'])
        else:
            amplitude=4.9;offset=2.5
            settings=dict(fs=1e6,N=262144,vref=5,bits=16,amplitudeVpp=amplitude,offsetV=offset,
                frequenciesHz=frequencies,settlingSeconds=args.settle,resource=args.resource,identity=initial['identity'],
                initialInstrument=initial,sourceFile=r'C:\Users\Public\Documents\Texas Instruments\Plabs-SAR-EVM\Device Files\ADS8860\Formatted Rx Data\Formatted Data RX File_0.bin',
                mode='sweep',supplementalFrequencyHz=249000,createdUtc=utc(),
                notes='0.1-decade grid plus 20 kHz and 250 kHz endpoints; 249 kHz diagnoses fs/4 harmonic overlap. Amplitude and offset fixed after initial low-frequency clipping check.')
            json_write(settings_path,settings)
        assert offset-amplitude/2>=0 and offset+amplitude/2<=5
        reader=CacheReader(settings['sourceFile'])
        # Establish PLABS activity before modifying the generator.
        baseline=time.time_ns();live_start=time.monotonic();status('checking_continuous_capture')
        while True:
            try:
                if reader.path.stat().st_mtime_ns>baseline:break
            except OSError:pass
            if time.monotonic()-live_start>60:raise TimeoutError('PLABS is not updating its cache. Enable continuous capture and resume.')
            time.sleep(.05)
        afg.command('OUTP1:STAT OFF')
        for command in ['OUTP1:IMP INF','SOUR1:FUNC:SHAP SIN','SOUR1:FREQ:MODE CW','SOUR1:VOLT:UNIT VPP',
                        'SOUR1:BURS:STAT OFF','SOUR1:AM:STAT OFF','SOUR1:FM:STAT OFF','SOUR1:PM:STAT OFF','SOUR1:FSK:STAT OFF']:
            afg.command(command)
        afg.command(f'SOUR1:VOLT:LEV:IMM:AMPL {amplitude:.12g}')
        afg.command(f'SOUR1:VOLT:LEV:IMM:OFFS {offset:.12g}')
        afg.command('SOUR1:FREQ:FIX 100');afg.command('OUTP1:STAT ON')
        for j,freq in enumerate(frequencies,1):
            if freq in completed:continue
            current=freq
            while True:
                command_time=utc();afg.command(f'SOUR1:FREQ:FIX {freq:.12g}')
                assert afg.query('*OPC?')=='1'
                actual=float(afg.query('SOUR1:FREQ:FIX?'))
                assert abs(actual-freq)<=max(.01,1e-7*freq)
                status('settling',f'Waiting {args.settle:g} seconds before accepting a subsequent completed record.')
                print(f'SET {j}/{len(frequencies)} {freq:.9f}Hz amplitude={amplitude:.4f}Vpp offset={offset:.4f}V',flush=True)
                time.sleep(args.settle);settled_ns=time.time_ns();settled_time=utc();status('awaiting_completed_record')
                b,r=reader.wait_record(freq,settled_ns,seen,status)
                if r['railHits']:
                    if rows:raise RuntimeError('Clipping detected after sweep settings were fixed; no amplitude compensation allowed.')
                    amplitude=round(amplitude-.1,2)
                    if amplitude<4:raise RuntimeError('Low-frequency clipping persists; inspect the actual wiring/reference.')
                    afg.command('OUTP1:STAT OFF');afg.command(f'SOUR1:VOLT:LEV:IMM:AMPL {amplitude:.12g}');afg.command('OUTP1:STAT ON')
                    settings['amplitudeVpp']=amplitude;json_write(settings_path,settings)
                    print(f'PREFLIGHT_REDUCED_AMPLITUDE {amplitude:.3f}Vpp before sweep began',flush=True)
                    continue
                break
            read_amp=float(afg.query('SOUR1:VOLT:LEV:IMM:AMPL?'));read_offset=float(afg.query('SOUR1:VOLT:LEV:IMM:OFFS?'))
            assert abs(read_amp-amplitude)<.002 and abs(read_offset-offset)<.002,'Generator amplitude/offset changed.'
            name=f'{j:03d}_AFG_{freq:.6f}Hz.bin'
            with (out/name).open('xb') as f:f.write(b)
            assert hashlib.sha256((out/name).read_bytes()).hexdigest()==r['sha256']
            row=dict(index=j,file=name,requestedHz=freq,generatorReadbackHz=actual,amplitudeVpp=amplitude,offsetV=offset,
                     **r,commandUtc=command_time,settledUtc=settled_time,savedUtc=utc(),supplemental=freq==249000.)
            with log.open('a',newline='',encoding='utf-8') as f:csv.DictWriter(f,fieldnames=fields).writerow(row)
            rows.append(row);seen.add(r['sha256']);status('captured')
            print(f'SAVED {len(rows)}/{len(frequencies)} requested={freq:.6f} measured={r["measuredHz"]:.6f}Hz input={r["sineVpp"]:.6f}Vpp rails={r["railHits"]}',flush=True)
        json_write(out/'instrument_at_sweep_end.json',afg.read_settings())
        status('complete','All required frequencies and the supplemental 249 kHz record preserved.')
        print(f'SWEEP_COMPLETE {len(rows)} records: {out}',flush=True)
    except BaseException as e:
        status('failed',f'{type(e).__name__}: {e}')
        (out/'error.txt').write_text(traceback.format_exc(),encoding='utf-8');raise
    finally:
        try:
            afg.write('OUTP1:STAT OFF')
            if settings is not None:
                original=settings.get('initialInstrument',initial)
                afg.write(f'SOUR1:FREQ:FIX {float(original["frequencyHz"]):.12g}')
            json_write(out/'instrument_after_shutdown.json',afg.read_settings())
            print('AFG_OUTPUT_OFF',flush=True)
        except Exception as shutdown_error:
            json_write(out/'shutdown_error.json',dict(error=str(shutdown_error),utc=utc()))
            print(f'AFG_SHUTDOWN_UNCONFIRMED {shutdown_error}',flush=True)
        finally:afg.close()

if __name__=='__main__':main()
