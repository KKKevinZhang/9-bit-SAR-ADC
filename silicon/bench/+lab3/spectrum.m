function [m,h,f,level,dbfs]=spectrum(x,fs,requested,H)
% One-sided Blackman-Harris power spectrum, integrated tone lobes.
x=double(x(:)); n=2*floor(numel(x)/2); x=x(1:n); df=fs/n;
assert(requested>0 && requested<fs/2,'Input %.8g Hz requires EOC Fs > %.8g S/s.',requested,2*requested);
assert(n>=1024 && requested/df>=16 && (fs/2-requested)/df>=10, ...
    'Record too short or tone too close to Nyquist. Use >=1024 codes and >=16 input cycles.');
assert(max(x)>min(x),'Constant ADC word.');
validateattributes(H,{'numeric'},{'scalar','integer','>=',2,'<=',100});
k=(0:n-1)'*2*pi/n;
w=0.35875-0.48829*cos(k)+0.14128*cos(2*k)-0.01168*cos(3*k);
z=fft((x-mean(x)).*w);
p=abs(z(1:n/2+1)).^2/(n*sum(w.^2)); p(2:end-1)=2*p(2:end-1);
f=(0:n/2)'*df;
[~,pk]=max(p(6:end)); pk=pk+5;
assert(abs(f(pk)-requested)<=max(1.5*df,0.002*requested) && pk<numel(p), ...
    'Strongest AC line at %.8g Hz; expected %.8g. Check capture and bit order.',f(pk),requested);
y=log(max(p(pk-1:pk+1),realmin));
delta=0.5*(y(1)-y(3))/(y(1)-2*y(2)+y(3));
fin=(pk-1+delta)*df;
orders=(1:H)'; alias=abs(mod(orders*fin+fs/2,fs)-fs/2);
centers=round(alias/df)+1; bin=(1:numel(p))'; radius=4;
dc=bin<=radius+1; sig=abs(bin-pk)<=radius;
dist=false(size(p)); status=repmat("resolved",H,1);
power=NaN(H,1); power(1)=sum(p(sig)); status(1)="fundamental";
lost=false;
for j=2:H
    band=abs(bin-centers(j))<=radius;
    if any(band & (sig|dc))
        status(j)="overlaps DC or H1"; lost=true; continue;
    end
    dist=dist|band;
    peers=abs(centers(2:end)-centers(j))<=2*radius;
    if nnz(peers)>1
        status(j)="merged harmonics";
    else
        power(j)=sum(p(band));
    end
end
noise=~(dc|sig|dist);
ps=power(1); pn=sum(p(noise)); pd=sum(p(dist)); rest=~(dc|sig);
spurBins=p; spurBins(~rest)=0;
localPeak=spurBins>=[0;spurBins(1:end-1)] & spurBins>=[spurBins(2:end);0] & rest;
candidates=find(localPeak);
bandPower=conv(spurBins,ones(2*radius+1,1),'same');
[spurPower,best]=max(bandPower(candidates));
sp=candidates(best);
% A merged harmonic group is integrated once; harmonic bins at H1/DC cannot be separated.
m=table(requested,fin,fs,n,df,10*log10(ps/pn),10*log10(pd/ps), ...
    10*log10(ps/sum(p(rest))),10*log10(ps/spurPower),f(sp),lost, ...
    'VariableNames',{'Requested_Hz','Fundamental_Hz','Fs_Sps','N','Bin_Hz','SNR_dB','THD_dBc','SNDR_dB','SFDR_dBc','Spur_Hz','HarmonicAtDCorH1'});
if lost
    m.SNR_dB=NaN; m.THD_dBc=NaN;
    warning('Harmonic aliases onto DC/H1. SNR/THD unavailable; SNDR/SFDR describe observable lines only.');
end
h=table(orders,alias,10*log10(power/ps),status,'VariableNames',{'Order','Folded_Hz','Level_dBc','Status'});
level=10*log10(max(p,realmin)/p(pk)); % Spectral peak presentation relative to fundamental peak
fullScalePower = 256^2/2; % RMS code power of a full-scale sine on a 9-bit ADC
m.Input_dBFS = 10*log10(ps/fullScalePower);
m.ENOB_bits = (m.SNDR_dB-1.76)/6.02;
dbfs = 10*log10(max(p,realmin)/fullScalePower);
end
