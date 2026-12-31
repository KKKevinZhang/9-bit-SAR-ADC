function [r,s] = lab2_analyze(codes,c,expectedHz)
if nargin<2, c=lab2_config(); end
if nargin<3, expectedHz=NaN; end
codes=double(codes(:)); N=numel(codes);
assert(N>=128 && mod(N,2)==0,'lab2:Length','Use an even record with at least 128 points.');
v=codes*c.vref/2^c.bits; x=v-mean(v);
n=(0:N-1).';
u=2*n/(N-1)-1;
w=besseli(0,c.windowBeta*sqrt(max(0,1-u.^2)))/besseli(0,c.windowBeta);
Y=fft(x.*w); df=c.fs/N;
P=abs(Y(1:N/2+1)).^2/(N*sum(w.^2)); P(2:end-1)=2*P(2:end-1);
f=(0:N/2).'*df;
band=f>=c.bandHz(1) & f<=c.bandHz(2);
dc=false(size(P)); dc(1:min(c.dcGuardBins+1,numel(P)))=true;
search=band & ~dc;
idx=find(search); [~,j]=max(P(search)); k0=idx(j);
delta=0;
if k0>1 && k0<numel(P)
    yy=log(max(P(k0-1:k0+1),realmin));
    den=yy(1)-2*yy(2)+yy(3);
    if abs(den)>eps, delta=max(-0.5,min(0.5,0.5*(yy(1)-yy(3))/den)); end
end
f0=(k0-1+delta)*df;
fund=lobe(k0,numel(P),c.mainLobeHalfBins)&band;
harm=false(size(P)); overlap=false; hf=zeros(size(c.harmonics)); hp=nan(size(hf));
for j=1:numel(c.harmonics)
    % Fold harmonics into the sampled Nyquist band.
    hf(j)=abs(mod(c.harmonics(j)*f0+c.fs/2,c.fs)-c.fs/2);
    kh=round(hf(j)/df)+1;
    hm=lobe(kh,numel(P),c.mainLobeHalfBins)&band;
    if any(hm&(fund|dc))
        overlap=true; continue
    end
    hp(j)=sum(P(hm));
    harm=harm|hm;
end
residual=band & ~dc & ~fund;
noise=residual & ~harm;
ps=sum(P(fund)); pn=sum(P(noise)); pr=sum(P(residual)); ph=sum(P(harm&residual));
assert(ps>0,'lab2:Signal','No fundamental signal found.');
r.N=N; r.fs=c.fs; r.frequencyHz=f0; r.expectedHz=expectedHz;
r.frequencyValid=~isfinite(expectedHz) || abs(f0-expectedHz)<=...
    max(c.frequencyToleranceHz,c.frequencyToleranceRelative*expectedHz);
r.SNR_dB=10*log10(ps/max(pn,realmin));
r.SNDR_dB=10*log10(ps/max(pr,realmin));
% Express the harmonic-to-fundamental RMS ratio in percent.
r.THD_pct=100*sqrt(ph/ps);
rp=P; rp(~residual)=-Inf; [peak,kspur]=max(rp);
if isfinite(peak)
    spurMask=lobe(kspur,numel(P),c.mainLobeHalfBins)&residual;
    pspur=sum(P(spurMask)); r.spurHz=f(kspur);
    r.SFDR_dBc=10*log10(ps/max(pspur,realmin));
else
    r.SFDR_dBc=Inf; r.spurHz=NaN;
end
r.input_dBFS=10*log10(ps/(c.vref^2/8));
r.inputVpp=2*sqrt(2*ps); r.offsetV=mean(v);
r.minimumCode=min(codes); r.maximumCode=max(codes);
r.railHits=nnz(codes==0 | codes==2^c.bits-1);
r.harmonicOverlap=overlap;
if overlap
    r.SNR_dB=NaN; r.THD_pct=NaN;
end
r.window="Kaiser beta="+string(c.windowBeta);
r.mainLobeHalfBins=c.mainLobeHalfBins;
r.bandLowHz=c.bandHz(1); r.bandHighHz=c.bandHz(2);
s.frequencyHz=f; s.powerV2=P; s.power_dBFS=10*log10(max(P,realmin)/(c.vref^2/8));
s.fundamentalMask=fund; s.harmonicMask=harm; s.noiseMask=noise;
s.harmonicHz=hf; s.harmonicPowerV2=hp;
end

function mask=lobe(k,L,b)
mask=false(L,1); k=max(1,min(L,k));
mask(max(1,k-b):min(L,k+b))=true;
end
