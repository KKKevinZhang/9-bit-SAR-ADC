import os
import argparse, ctypes, json
from pathlib import Path
from datetime import datetime,timezone
p=argparse.ArgumentParser(); p.add_argument('--out',required=True); args=p.parse_args()
v=ctypes.WinDLL(r'C:\Windows\System32\visa64.dll')
U=ctypes.c_uint32; S=ctypes.c_int32
v.viOpenDefaultRM.argtypes=[ctypes.POINTER(U)]; v.viOpenDefaultRM.restype=S
v.viOpen.argtypes=[U,ctypes.c_char_p,U,U,ctypes.POINTER(U)]; v.viOpen.restype=S
v.viSetAttribute.argtypes=[U,U,ctypes.c_size_t]; v.viSetAttribute.restype=S
v.viWrite.argtypes=[U,ctypes.c_void_p,U,ctypes.POINTER(U)]; v.viWrite.restype=S
v.viRead.argtypes=[U,ctypes.c_void_p,U,ctypes.POINTER(U)]; v.viRead.restype=S
v.viClose.argtypes=[U]; v.viClose.restype=S
def check(status,operation):
    if status<0: raise RuntimeError(f'{operation}: VISA status {status} / 0x{status&0xffffffff:08X}')
rm=U(); check(v.viOpenDefaultRM(ctypes.byref(rm)),'open manager')
session=U(); resource=os.environ['AFG_VISA_RESOURCE']
try:
    check(v.viOpen(rm,resource.encode(),0,10000,ctypes.byref(session)),'open AFG')
    check(v.viSetAttribute(session,0x3FFF001A,5000),'set communication timeout')
    def query(command):
        b=(command+'\n').encode('ascii'); n=U()
        check(v.viWrite(session,b,len(b),ctypes.byref(n)),command+' write')
        buf=ctypes.create_string_buffer(4096)
        check(v.viRead(session,buf,len(buf),ctypes.byref(n)),command+' read')
        reply=buf.raw[:n.value].decode('ascii').strip()
        print(f'{command} = {reply}',flush=True)
        return reply
    identity=query('*IDN?')
    assert 'TEKTRONIX' in identity.upper() and 'AFG3022C' in identity.upper()
    q=dict(resource=resource,identity=identity,queriedAtUtc=datetime.now(timezone.utc).isoformat(),interface='Installed Windows VISA native API; read-only SCPI queries')
    commands=dict(output1='OUTP1:STAT?',loadOhms='OUTP1:IMP?',shape='SOUR1:FUNC:SHAP?',
        frequencyHz='SOUR1:FREQ:FIX?',frequencyMode='SOUR1:FREQ:MODE?',voltageUnit='SOUR1:VOLT:UNIT?',
        amplitude='SOUR1:VOLT:LEV:IMM:AMPL?',offsetV='SOUR1:VOLT:LEV:IMM:OFFS?',
        burst='SOUR1:BURS:STAT?',AM='SOUR1:AM:STAT?',FM='SOUR1:FM:STAT?',
        PM='SOUR1:PM:STAT?',FSK='SOUR1:FSK:STAT?',output2='OUTP2:STAT?')
    for name,command in commands.items(): q[name]=query(command)
    q['errorQueue']=query('SYST:ERR:NEXT?')
    out=Path(args.out); out.mkdir(parents=True,exist_ok=True)
    (out/'AFG_settings_readback.json').write_text(json.dumps(q,indent=2),encoding='utf-8')
    print('AFG_QUERY_COMPLETE',flush=True)
finally:
    if session.value:v.viClose(session)
    v.viClose(rm)
