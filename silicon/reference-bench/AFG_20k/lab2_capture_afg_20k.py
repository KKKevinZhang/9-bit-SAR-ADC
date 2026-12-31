import os
from pathlib import Path
import argparse,csv,hashlib,time
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "sweep"))
from lab2_afg_sweep import VisaAFG,CacheReader,utc,json_write

def main():
    p=argparse.ArgumentParser();p.add_argument('--out',required=True);args=p.parse_args()
    out=Path(args.out);out.mkdir(parents=True,exist_ok=True)
    assert not (out/'AFG_20kHz.bin').exists(),'Do not overwrite a previous capture.'
    resource=os.environ['AFG_VISA_RESOURCE']
    afg=VisaAFG(resource,out/'scpi_log.csv')
    def status(state,message=''):
        json_write(out/'capture_status.json',dict(state=state,message=message,updatedUtc=utc()))
    try:
        before=afg.read_settings();json_write(out/'instrument_before.json',before)
        assert 'AFG3022C' in before['identity']
        afg.command('OUTP1:STAT OFF')
        for command in ['OUTP1:IMP INF','SOUR1:FUNC:SHAP SIN','SOUR1:FREQ:MODE CW','SOUR1:VOLT:UNIT VPP',
            'SOUR1:BURS:STAT OFF','SOUR1:AM:STAT OFF','SOUR1:FM:STAT OFF','SOUR1:PM:STAT OFF','SOUR1:FSK:STAT OFF',
            'SOUR1:VOLT:LEV:IMM:AMPL 4.9','SOUR1:VOLT:LEV:IMM:OFFS 2.5','SOUR1:FREQ:FIX 20000','OUTP1:STAT ON']:
            afg.command(command)
        configured=afg.read_settings();json_write(out/'instrument_during_capture.json',configured)
        assert float(configured['frequencyHz'])==20000 and float(configured['amplitude'])==4.9
        assert float(configured['offsetV'])==2.5 and float(configured['loadOhms'])>1e6
        status('settling','AFG 20 kHz, 4.9 Vpp, 2.5 V offset, High-Z; waiting 10 seconds.')
        print('AFG_20KHZ_ON: waiting 10 seconds for settling',flush=True)
        time.sleep(10);not_before=time.time_ns();settled=utc()
        status('awaiting_capture','AFG has settled at 20 kHz. Ready for one completed PLABS capture.')
        print('READY_FOR_CAPTURE: AFG settled at 20 kHz',flush=True)
        reader=CacheReader(r'C:\Users\Public\Documents\Texas Instruments\Plabs-SAR-EVM\Device Files\ADS8860\Formatted Rx Data\Formatted Data RX File_0.bin')
        b,r=reader.wait_record(20000,not_before,set(),status,timeout=180)
        assert r['railHits']==0,'ADC rail codes observed.'
        with (out/'AFG_20kHz.bin').open('xb') as f:f.write(b)
        assert hashlib.sha256((out/'AFG_20kHz.bin').read_bytes()).hexdigest()==r['sha256']
        r.update(file='AFG_20kHz.bin',requestedHz=20000,generatorVpp=4.9,generatorOffsetV=2.5,
            fs=1e6,vref=5,settledUtc=settled,savedUtc=utc())
        json_write(out/'capture_metadata.json',r)
        with (out/'capture_log.csv').open('w',newline='',encoding='utf-8') as f:
            w=csv.DictWriter(f,fieldnames=list(r));w.writeheader();w.writerow(r)
        status('complete','One newly completed 262,144-sample AFG 20 kHz record preserved.')
        print(f'CAPTURE_COMPLETE frequency={r["measuredHz"]:.6f}Hz ADC={r["sineVpp"]:.6f}Vpp range={r["minV"]:.6f}-{r["maxV"]:.6f}V sha256={r["sha256"]}',flush=True)
    except BaseException as e:
        status('failed',f'{type(e).__name__}: {e}');raise
    finally:
        try:
            afg.write('OUTP1:STAT OFF')
            json_write(out/'instrument_after_shutdown.json',afg.read_settings())
            print('AFG_OUTPUT_OFF',flush=True)
        finally:afg.close()

if __name__=='__main__':main()
