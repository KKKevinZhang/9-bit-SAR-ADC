function folder = page5_current_monitor(cfg)
% Sweep ADC supply power with the current monitor and oscilloscope.
if nargin<1, cfg=lab3_config(5); end
liveReference=isfield(cfg,'monitorReferenceCh') && ~isempty(cfg.monitorReferenceCh);
required=["monitorScope","monitorSenseCh"];
if liveReference
    required=[required,"monitorReferenceCh","monitorDutRailV"];
else
    required=[required,"monitorRailCh","monitorZeroV"];
end
for field=required
    assert(isfield(cfg,field),'Set cfg.%s first (see setup instructions).',field);
end
validateattributes(cfg.monitorSenseCh,{'numeric'},{'scalar','integer','>=',1,'<=',4});
if liveReference
    validateattributes(cfg.monitorReferenceCh,{'numeric'},{'scalar','integer','>=',1,'<=',4});
    validateattributes(cfg.monitorDutRailV,{'numeric'},{'scalar','finite','>',0.8,'<',1.2});
    secondCh=cfg.monitorReferenceCh;
    fprintf('Live VCM reference: CH%d - CH%d; fixed DUT supply %.6g V. Old monitorZeroV is ignored.\n', ...
        cfg.monitorSenseCh,secondCh,cfg.monitorDutRailV);
else
    validateattributes(cfg.monitorZeroV,{'numeric'},{'scalar','finite','>=',-0.05,'<=',2.5});
    validateattributes(cfg.monitorRailCh,{'numeric'},{'scalar','integer','>=',1,'<=',4});
    secondCh=cfg.monitorRailCh;
end
assert(cfg.monitorSenseCh~=secondCh,'Use distinct scope channels.');
validateattributes(cfg.powerFs,{'numeric'},{'vector','finite','positive','increasing','nonempty'});
assert(all(cfg.powerFs*cfg.clockPerConversion<=cfg.maxBoardClockHz*(1+1e-10)), ...
    'Requested sweep exceeds the configured safe board clock.');
assert(cfg.powerToneHz<min(cfg.powerFs)/2,'The input tone must remain below Nyquist.');
if ~isfield(cfg,'monitorVerifyDigital'), cfg.monitorVerifyDigital=false; end
validateattributes(cfg.monitorVerifyDigital,{'logical'},{'scalar'});
if cfg.monitorVerifyDigital
    assert(cfg.captureMode=="dslogic",'Digital verification requires captureMode="dslogic".');
else
    fprintf('DSLogic disabled: sampling frequency is nominal (generator readback); ADC conversion is NOT verified.\n');
end
if ~isfield(cfg,'monitorReadCount'), cfg.monitorReadCount=5; end
validateattributes(cfg.monitorReadCount,{'numeric'},{'scalar','integer','positive'});
if ~isfield(cfg,'monitorOtherRails'), cfg.monitorOtherRails=table; end
assert(istable(cfg.monitorOtherRails),'monitorOtherRails must be a rail mapping table.');
if isfield(cfg,'monitorSensitivityVperA') && ~isempty(cfg.monitorSensitivityVperA)
    K=cfg.monitorSensitivityVperA;
else
    assert(isfield(cfg,'monitorRshuntOhm') && isfield(cfg,'monitorGain'), ...
        'Set monitorSensitivityVperA, or provide the actual shunt resistance and amplifier gain.');
    validateattributes(cfg.monitorRshuntOhm,{'numeric'},{'scalar','finite','positive'});
    validateattributes(cfg.monitorGain,{'numeric'},{'scalar','finite','positive'});
    K=cfg.monitorRshuntOhm*cfg.monitorGain;
end
validateattributes(K,{'numeric'},{'scalar','finite','positive'});
fprintf('Current monitor sensitivity: %.9g V/A.\n',K);
if ~liveReference
    fprintf('Fixed zero offset: %.9g V.\n',cfg.monitorZeroV);
end

scope=[];
scopeIdentity="manual";
if strlength(string(cfg.monitorScope))>0
    address=string(cfg.monitorScope);
    if address=="auto"
        devices=visadevlist;
        model=regexprep(upper(string(devices.Model)),'[^A-Z0-9]','');
        matches=model=="MSOX3104G";
        assert(nnz(matches)==1,'Select the scope ResourceName from visadevlist in cfg.monitorScope.');
        address=string(devices.ResourceName(matches));
    end
    scope=visadev(address);
    configureTerminator(scope,"LF"); scope.Timeout=30;
    scopeIdentity=strip(string(writeread(scope,"*IDN?")));
    parts=strip(split(upper(scopeIdentity),","));
    assert(numel(parts)>=2 && any(contains(parts(1),["KEYSIGHT","AGILENT"])) && ...
        regexprep(parts(2),'[^A-Z0-9]','')=="MSOX3104G", ...
        'Scope SCPI backend is for MSOX3104G. Use monitorScope="" for another model: %s',scopeIdentity);
    for ch=[cfg.monitorSenseCh,secondCh]
        assert(strip(upper(writeread(scope,sprintf(':CHAN%d:COUP?',ch))))=="DC", ...
            'Set scope CH%d to DC coupling.',ch);
    end
    window=number(scope,":TIM:RANG?");
    assert(window>=max(10/cfg.powerToneHz,10/min(cfg.powerFs)), ...
        'Set scope time window to at least 10 input/clock periods (e.g. 10 ms/div).');
end
if ~isfolder(cfg.outputRoot), mkdir(cfg.outputRoot); end
[~,tag]=fileparts(tempname(cfg.outputRoot));
folder=fullfile(cfg.outputRoot,sprintf('P5_CurrentMonitor_%s_%s', ...
    char(datetime('now','Format','yyyyMMdd_HHmmss')),tag));
mkdir(folder);
save(fullfile(folder,'settings.mat'),'cfg','K');
writelines(scopeIdentity,fullfile(folder,'scope_id.txt'));
fprintf('Page 5 1 V rail results: %s\n',folder);

if cfg.monitorVerifyDigital
    lab3.captureDslogic(cfg,0.020,"",fullfile(folder,'dslogic_check.log'));
else
    writelines("DSLogic skipped; frequency is nominal, not measured EOC.", ...
        fullfile(folder,'digital_verification_skipped.txt'));
end
[v,identity]=lab3.openFG(cfg.generator);
guard=onCleanup(@() lab3.off(v));
writelines(identity,fullfile(folder,'generator_id.txt'));
rows=table;
for k=1:numel(cfg.powerFs)
    target=cfg.powerFs(k); clock=target*cfg.clockPerConversion;
    point=fullfile(folder,sprintf('%02d_%.9gSps',k,target)); mkdir(point);
    fprintf('\nPage 5 point %d/%d: %.9g S/s\n',k,numel(cfg.powerFs),target);
    state=lab3.generator(v,cfg,cfg.powerToneHz,clock,k==1);
    save(fullfile(point,'stimulus.mat'),'state','target');
    nominalFs=state.clockHz/cfg.clockPerConversion;
    if cfg.monitorVerifyDigital
        seconds=max(2/cfg.powerToneHz,128/target);
        raw=fullfile(point,'capture.csv');
        lab3.captureDslogic(cfg,seconds,raw,fullfile(point,'capture.log'));
        d=verifyConversion(raw,cfg,target,clock);
        save(fullfile(point,'verification.mat'),'d');
        fprintf('Measured CLK %.9g Hz; measured EOC %.9g S/s; %d codes; stable read after EOC rise %.0f ns.\n', ...
            d.Clock_Hz,d.Fs_Sps,d.Count,d.ReadAfterRise_ns);
    else
        d=struct('Clock_Hz',NaN,'Fs_Sps',NaN,'Count',NaN,'ReadAfterRise_ns',NaN);
        fprintf('DSLogic skipped. Generator CLK readback %.9g Hz; nominal Fs %.9g S/s.\n', ...
            state.clockHz,nominalFs);
    end

    Vs=zeros(cfg.monitorReadCount,1); second=Vs;
    for j=1:cfg.monitorReadCount
        if isempty(scope)
            Vs(j)=str2double(input('Current monitor output average (V): ','s'));
            if liveReference
                second(j)=str2double(input('Actual monitor VCM average (V): ','s'));
            else
                second(j)=str2double(input('Measured ADC 1 V OUT voltage (V): ','s'));
            end
        else
            % Both averages are taken from the same completed acquisition.
            writeline(scope,sprintf(':DIGitize CHANnel%d,CHANnel%d',cfg.monitorSenseCh,secondCh));
            assert(str2double(writeread(scope,"*OPC?"))==1,'Scope acquisition did not complete.');
            Vs(j)=number(scope,sprintf(':MEASure:VAVerage? DISPlay,CHANnel%d',cfg.monitorSenseCh));
            second(j)=number(scope,sprintf(':MEASure:VAVerage? DISPlay,CHANnel%d',secondCh));
        end
    end
    if liveReference
        reference=second;
        V=repmat(cfg.monitorDutRailV,size(Vs));
        referenceMode="live_VCM";
    else
        reference=repmat(cfg.monitorZeroV,size(Vs));
        V=second;
        referenceMode="fixed_zero";
    end
    assert(all(isfinite(Vs)&Vs>=-0.05&Vs<=2.5) && ...
        all(isfinite(reference)&reference>=-0.05&reference<=2.5) && ...
        all(isfinite(V)&V>0.8&V<1.2), ...
        'Invalid sense/reference voltage or ADC supply. Check scope coupling, scale and wiring.');
    diffV=Vs-reference;
    I=diffV/K;
    P=V.*I;
    readings=table(Vs,V,I,P,reference,diffV,repmat(~liveReference,size(Vs)), ...
        'VariableNames',{'Sense_V','DutRail_V','Current_A','Power_W','Reference_V','Differential_V','DutRailMeasured'});
    writetable(readings,fullfile(point,'monitor_readings.csv'));
    if liveReference && any(Vs>=2.35)
        warning('Sense output is close to the 2.5 V monitor supply. Inspect for clipping; do not use saturated data.');
    end
    assert(mean(I)>=0,'Negative measured mean current. Check reference, shunt polarity and wiring.');
    otherPower=0;
    if height(cfg.monitorOtherRails)>0
        extra=lab3.readRails(cfg.monitorOtherRails,cfg.powerReadCount);
        writetable(extra,fullfile(point,'other_rails.csv'));
        otherPower=sum(extra.Power_W);
    end
    row=table(target,state.clockHz,d.Clock_Hz,d.Fs_Sps,d.Count,d.ReadAfterRise_ns, ...
        mean(Vs),mean(reference),K,mean(V),mean(I),std(I),mean(P),otherPower,mean(P)+otherPower, ...
        'VariableNames',{'Target_Sps','RequestedClock_Hz','MeasuredClock_Hz','Eoc_Sps', ...
        'ValidCodes','ReadAfterEocRise_ns','Sense_V','Zero_V','Sensitivity_V_per_A', ...
        'DutRail_V','Current_A','CurrentStd_A','Measured1VRail_W','OtherMeasuredRails_W','TotalMeasured_W'});
    row.Reference_V=mean(reference);
    row.Differential_V=mean(diffV);
    row.ReferenceMode=referenceMode;
    row.DutRailMeasured=~liveReference;
    row.NominalFs_Sps=nominalFs;
    row.DigitalVerified=cfg.monitorVerifyDigital;
    if isempty(rows), rows=row; else, rows=[rows;row]; end %#ok<AGROW>
    writetable(rows,fullfile(folder,'summary.csv'));
    fprintf('Sense %.6g V; reference %.6g V; difference %.6g V; ADC supply %.6g V.\n', ...
        mean(Vs),mean(reference),mean(diffV),mean(V));
    fprintf('1 V rail: I = %.6g uA, P = %.6g uW (%.6g mW).\n',1e6*mean(I),1e6*mean(P),1e3*mean(P));
    fig=figure('Visible','off','Color','w');
    figGuard=onCleanup(@() close(fig));
    if cfg.monitorVerifyDigital
        plotFs=rows.Eoc_Sps;
        freqLabel='Measured ADC sampling frequency (S/s)';
    else
        plotFs=rows.NominalFs_Sps;
        freqLabel='Nominal ADC sampling frequency (S/s)';
    end
    if height(cfg.monitorOtherRails)>0
        semilogx(plotFs,1e3*[rows.Measured1VRail_W,rows.OtherMeasuredRails_W,rows.TotalMeasured_W], ...
            'o-','LineWidth',1.3);
        legend('1 V rail','Other measured rails','Sum of measured rails','Location','best');
    else
        semilogx(plotFs,1e3*rows.Measured1VRail_W,'o-','LineWidth',1.3);
    end
    grid on; box on; xlabel(freqLabel);
    ylabel('Measured power (mW)'); title('ADC Power Consumption (Measured Rails)');
    if liveReference
        title('ADC Power Consumption (Fixed 1 V Rail Voltage)');
        if height(cfg.monitorOtherRails)>0, title('ADC Power Consumption (Fixed 1 V Rail + Other Rails)'); end
    end
    lab3.savePlot(fig,folder,'sweep');
    ax=gca; lines=findobj(ax,'Type','line');
    for h=reshape(lines,1,[]), h.YData=h.YData*1000; end
    ylabel('Power (\muW)');
    lab3.savePlot(fig,folder,'sweep_uW'); clear figGuard
end
clear guard
fprintf('Finished: %s\n',folder);
end

function d=verifyConversion(file,c,target,clock)
T=readtable(file,'NumHeaderLines',3,'VariableNamingRule','preserve');
rate=c.dslogicRateHz;
t=round(T{:,1}*rate);
assert(numel(t)>2 && all(diff(t)>0),'Invalid capture time axis.');
bus=T{:,cellstr(string(c.bitsLSBfirst))};
eoc=T{:,char(c.eoc)}; clk=T{:,char(c.clock)};
assert(all(bus==0|bus==1,'all') && all(eoc==0|eoc==1) && all(clk==0|clk==1), ...
    'Expected explicit binary states.');
words=uint16(bus*(2.^(0:8))');
cr=t(find(diff(clk)==1)+1); cp=diff(cr);
assert(numel(cr)>=64 && mean(cp)>=4 && all(abs(cp-mean(cp))<=max(2,0.02*mean(cp))), ...
    'CLK missing, irregular or undersampled.');
fc=rate/mean(cp);
assert(abs(fc/clock-1)<=0.02,'Actual CLK differs from generator.');
er=t(find(diff(eoc)==1)+1); ir=find(diff(eoc)==-1)+1;
assert(~isempty(er)&&~isempty(ir),'No complete EOC pulses.');
af=t(ir); cycle=discretize(af,[cr;Inf]); pair=discretize(af,[er;Inf]);
eligible=clk(ir)==1 & ~isnan(cycle) & ~isnan(pair);
ix=find(eligible); widths=af(ix)-er(pair(ix));
ix=ix(widths>=c.minEocHighTicks);
assert(numel(ix)>=64,'Too few qualified EOCs.');
f=af(ix); r=er(pair(ix)); cyc=cycle(ix);
stride=c.clockPerConversion;
completeHigh=numel(cr)-double(clk(end)==1);
assert(all(diff(cyc)==stride) && cyc(1)<=1+stride && completeHigh-cyc(end)<stride+1, ...
    'Missing or duplicate conversion events across CLK cycles.');
fs=rate/mean(diff(f));
assert(abs(fs/target-1)<=0.02,'Measured EOC rate is not the requested sample rate.');

changes=t([false;diff(double(words))~=0]);
found=false;
for offset=2:min(24,min(f-r)-2)
    q=r+offset;
    near=ismember(q,changes)|ismember(q-1,changes)|ismember(q+1,changes);
    if any(near), continue; end
    x=words(discretize(q,[t;Inf]));
    active=true;
    for bit=1:9
        b=bitget(x,bit); active=active && any(b==0) && any(b==1);
    end
    if active && double(max(x))-double(min(x))>=64
        found=true; break
    end
end
assert(found,'No verified stable all-bit ADC read window. Check EOC and DOUT; do not report this point.');
d=struct('Clock_Hz',fc,'Fs_Sps',fs,'Count',numel(f),'ReadAfterRise_ns',offset/rate*1e9, ...
    'CodeMin',double(min(x)),'CodeMax',double(max(x)));
end

function x=number(v,q)
x=str2double(writeread(v,q));
assert(isfinite(x) && abs(x)<1e10,'Invalid scope measurement for %s.',q);
end
