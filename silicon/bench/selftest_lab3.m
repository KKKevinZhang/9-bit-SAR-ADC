function selftest_lab3()
% Regression checks with synthetic CSV and no physical instruments.
c = lab3_config(2);
c.delayNs = -16;
root = tempname;
mkdir(root);
guard = onCleanup(@() rmdir(root,'s'));
fs = 1e6;
n = 8192;
t = (0:n-1)'/fs;
code = round(255.5+220*sin(2*pi*2000*t));
file = fullfile(root,'synthetic.csv');
writeCapture(file,t,code,true(n,1));
[s,d] = lab3.decode(file,c);
assert(isequal(s.Code,code) && abs(d.fsHz/fs-1)<1e-9 && d.nearTransitions==0);
assert(d.shortPulses==n && all(abs((s.EocTime_s-s.ReadTime_s)*1e9-16)<1e-4));
assert(d.missingCycles==0 && d.duplicateCycles==0 && abs(d.clockHz/fs-1)<1e-9);
[m,h,f,~,dbfs] = lab3.spectrum(s.Code,d.fsHz,2000,c.maxHarmonic);
assert(abs(m.Fundamental_Hz-2000)<3 && m.SNDR_dB>52);
lab3.plotSpectrum(2,s,m,h,f,dbfs,root);
im = imfinfo(fullfile(root,'page2_spectrum.png'));
assert(im.Width==3840 && im.Height==2160,'Unexpected PNG dimensions.');

bad = c; bad.minEocHighTicks = 1;
expectDecodeError(file,bad);
file = fullfile(root,'divided.csv');
keep = mod((0:n-1)',2)==0;
writeCapture(file,t,code,keep);
expectDecodeError(file,c);
c.clockPerConversion = 2;
[s,d] = lab3.decode(file,c);
assert(isequal(s.Code,code(keep)) && abs(2*d.fsHz/fs-1)<1e-9);
c.encoding = "twos_complement";
[s,~] = lab3.decode(file,c);
assert(isequal(s.Code,double(bitxor(uint16(code(keep)),uint16(256)))));

fin = 213123.4;
x = 180*sin(2*pi*fin*t)+1.8*sin(2*pi*2*fin*t)+0.9*sin(2*pi*3*fin*t);
[m,h] = lab3.spectrum(x,fs,fin,5);
assert(abs(m.SFDR_dBc-40)<0.1 && abs(m.THD_dBc-10*log10(0.01^2+0.005^2))<0.1);
assert(abs(h.Folded_Hz(3)-(fs-3*fin))<fs/n && m.SNR_dB>70);
[m,~] = lab3.spectrum(sin(2*pi*250e3*t),fs,250e3,5);
assert(m.HarmonicAtDCorH1 && isnan(m.THD_dBc));

phase = ((0:2^19-1)'+0.5)/2^19;
ideal = min(511,max(0,floor(256+256*sin(2*pi*phase))));
[L,R] = lab3.linearity(ideal);
assert(max(abs(L.DNL_LSB(2:511)))<0.02 && R.ZeroCountInterior==0 && R.FullScale);
ideal(ideal==257) = 258;
[L,R] = lab3.linearity(ideal);
assert(L.DNL_LSB(258)==-1 && R.ZeroCountInterior==1);
[~,R] = lab3.linearity(ideal(ideal>=40 & ideal<=480),true);
assert(R.FirstCode==40 && R.LastCode==480 && ~R.FullScale);
fprintf('PASS: edge qualification, bit order, duplicate/missing checks, spectrum PNG and DNL/INL.\n');
end

function writeCapture(file,t,code,keep)
n = numel(t);
b = double(bitget(repmat(uint16(code),1,9),repmat(1:9,n,1)));
bus = repelem(b,7,1);
bus(~repmat([true;true;true;false;false;false;false],n,1),:) = 0;
times = reshape((t+[0,100,300,320,340,344,520]*1e-9)',[],1);
eoc = repelem(keep,7,1).*repmat([0;1;1;0;1;0;0],n,1);
clock = repmat([0;0;1;1;1;1;0],n,1);
% Put an unused channel between CLK and two data columns to test header mapping.
[f,msg] = fopen(file,'wt');
assert(f~=-1,'%s',msg);
closed = onCleanup(@() fclose(f));
fprintf(f,'; Sample rate: 250 MHz\nTime(s),10,11,8,9,7,6,5,4,3,2,1,0\n');
fprintf(f,['%.12g' repmat(',%d',1,12) '\n'], ...
    [times,clock,zeros(size(clock)),bus(:,9),eoc,bus(:,8:-1:1)]');
end

function expectDecodeError(file,c)
try
    lab3.decode(file,c);
catch err
    assert(contains(err.message,'EOC / CLK mismatch'),'%s',err.message);
    return
end
error('Expected the decoder to reject incomplete or duplicate conversions.');
end
