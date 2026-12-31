function state = generator(v,c,tone,clock,initialize)
% Retain the calibrated load convention; choose SCPI commands by model.
validateattributes([tone clock c.sineVpp c.clockVpp],{'numeric'},{'positive','finite'});
validateattributes(c.clockDutyPct,{'numeric'},{'scalar','finite','>',0,'<',100});
id=strip(split(upper(strip(writeread(v,"*IDN?"))),","));
assert(numel(id)>=2,'Invalid generator identity.');
tek=contains(id(1),"TEKTRONIX") && ismember(id(2),["AFG3022C","AFG3052C"]);
shape2="SQU"; loadQuery="LOAD?"; dutyQuery="SOUR2:FUNC:SQU:DCYC?";
shapeQuery="FUNC?";
if tek
    shape2="PULS";
    loadQuery="IMP?";
    dutyQuery="SOUR2:PULS:DCYC?";
    shapeQuery="FUNC:SHAP?";
end
if initialize
    lab3.off(v);
    if tek
        verify(v,"OUTP1?",0);
        verify(v,"OUTP2?",0);
    end
    send(v,"*CLS");
    if ~tek, send(v,"SOUR1:TRAC OFF"); end
    offset=c.sineOffsetV;
    if isnan(offset), offset=number(v,"SOUR1:VOLT:OFFS?"); end
    for ch=1:2
        s="SOUR"+ch+":";
        if tek
            send(v,s+"FREQ:CONC OFF");
            send(v,s+"VOLT:CONC OFF");
            modes=["BURS","AM","FM","PM","FSK","PWM"];
            send(v,s+"COMB:FEED """"");
        else
            send(v,s+"FREQ:COUP:STAT OFF");
            send(v,s+"VOLT:COUP:STAT OFF");
            modes=["BURS","AM","FM","PM","FSK","PWM","BPSK","SUM"];
        end
        for mode=modes
            send(v,s+mode+":STAT OFF");
        end
        send(v,s+"FREQ:MODE CW");
        send(v,"OUTP"+ch+":POL NORM");
    end
    setup(v,1,"SIN",tone,c.sineVpp,offset,tek);
    setup(v,2,shape2,clock,c.clockVpp,c.clockOffsetV,tek);
    if ~tek, send(v,"SOUR2:FUNC:SQU:DCYC "+compose("%.9g",c.clockDutyPct)); end
end
if tek
    % AFG3000C uses PULSE for adjustable duty. Maintain duty in a frequency sweep.
    if ~initialize
        send(v,"SOUR1:FREQ "+compose("%.12g",tone));
        send(v,"SOUR2:FREQ "+compose("%.12g",clock));
    end
    send(v,"SOUR2:PULS:DCYC "+compose("%.9g",c.clockDutyPct));
elseif ~initialize
    send(v,"SOUR1:FREQ "+compose("%.12g",tone));
    send(v,"SOUR2:FREQ "+compose("%.12g",clock));
end
state.toneHz=verify(v,"SOUR1:FREQ?",tone);
assert(startsWith(strip(upper(writeread(v,"SOUR1:"+shapeQuery))),"SIN") && ...
    startsWith(strip(upper(writeread(v,"SOUR2:"+shapeQuery))),shape2),'Waveform readback mismatch.');
state.clockHz=verify(v,"SOUR2:FREQ?",clock);
state.sineVpp=verify(v,"SOUR1:VOLT?",c.sineVpp);
state.sineOffset=number(v,"SOUR1:VOLT:OFFS?");
if isfinite(c.sineOffsetV), verify(v,"SOUR1:VOLT:OFFS?",c.sineOffsetV); end
state.clockLow=verify(v,"SOUR2:VOLT:LOW?",c.clockOffsetV-c.clockVpp/2);
state.clockHigh=verify(v,"SOUR2:VOLT:HIGH?",c.clockOffsetV+c.clockVpp/2);
if tek
    state.duty=verify(v,dutyQuery,c.clockDutyPct,0.01);
else
    state.duty=verify(v,dutyQuery,c.clockDutyPct);
end
state.loadOhm=[number(v,"OUTP1:"+loadQuery),number(v,"OUTP2:"+loadQuery)];
if initialize
    send(v,"OUTP2 ON");
    send(v,"OUTP1 ON");
end
verify(v,"OUTP1?",1); verify(v,"OUTP2?",1);
pause(c.settleSeconds);
fprintf('CH1 %.9g Hz, %.3g Vpp, offset %.3g V | CH2 %.9g Hz, %.3g to %.3g V, %.4g%% duty\n', ...
    state.toneHz,state.sineVpp,state.sineOffset,state.clockHz,state.clockLow,state.clockHigh,state.duty);
end

function setup(v,ch,shape,hz,vpp,offset,tek)
s="SOUR"+ch+":";
if tek
    send(v,s+"FUNC:SHAP "+shape);
    if shape=="PULS"
        send(v,s+"PULS:TRAN:LEAD MIN");
        send(v,s+"PULS:TRAN:TRA MIN");
        send(v,s+"PULS:DEL 0");
        send(v,s+"PULS:HOLD DUTY");
        send(v,s+"PULS:DCYC 50");
    end
else
    send(v,s+"FUNC "+shape);
end
send(v,s+"FREQ "+compose("%.12g",hz));
send(v,s+"VOLT:UNIT VPP");
if tek
    assert(strip(upper(writeread(v,s+"VOLT:UNIT?")))== "VPP",'Generator voltage unit is not Vpp.');
end
send(v,s+"VOLT:OFFS 0");
send(v,s+"VOLT "+compose("%.12g",vpp));
send(v,s+"VOLT:OFFS "+compose("%.12g",offset));
end

function send(v,cmd)
writeline(v,cmd);
err=strip(writeread(v,"SYST:ERR?"));
assert(str2double(extractBefore(err,","))==0,'%s returned %s',cmd,err);
end

function x=number(v,q)
x=str2double(writeread(v,q));
assert(isfinite(x),'Invalid readback from %s',q);
end

function x=verify(v,q,target,tolerance)
if nargin<4, tolerance=1e-4; end
x=number(v,q);
assert(abs(x-target)<=max(tolerance,abs(target)*1e-6),'%s returned %.9g, expected %.9g',q,x,target);
end
