function r = lab2_linearity(data,c,method,outDir)
if nargin<2, c=lab2_config(); end
if nargin<3, method="bestfit"; end
if nargin<4, outDir=""; end
L=2^c.bits; H=zeros(L,1);
if isnumeric(data)
    codes=double(data(:));
    assert(all(codes>=0 & codes<L & codes==floor(codes)),'lab2:Codes','Invalid ADC codes.');
    H=accumarray(codes+1,1,[L,1]);
else
    files=string(data);
    for j=1:numel(files)
        codes=lab2_read_bin(files(j),c,[]);
        H=H+accumarray(codes+1,1,[L,1]);
    end
end
total=sum(H); assert(total>0,'lab2:Empty','No histogram samples.');
lo=find(H>0,1,'first')-1; hi=find(H>0,1,'last')-1;
first=max(1,lo+c.linearityTrimCodes); last=min(L-2,hi-c.linearityTrimCodes);
assert(last-first>=100,'lab2:Coverage','Insufficient tested code range.');
k=(first:last).';
CDF=cumsum(H)/total;
T=-cos(pi*CDF); % Normalized upper transition for code 0, code 1, ...
lower=T(k); upper=T(k+1);
edges=[first-0.5;k+0.5]; transitions=[lower(1);upper];
if string(method)=="bestfit"
    p=polyfit(edges,transitions,1);
elseif string(method)=="endpoint"
    p(1)=(transitions(end)-transitions(1))/(edges(end)-edges(1));
    p(2)=transitions(1)-p(1)*edges(1);
else
    error('lab2:Method','Use bestfit or endpoint.');
end
assert(p(1)>0,'lab2:Fit','Invalid sine CDF fit.');
r.code=k;
r.DNL_LSB=(upper-lower)/p(1)-1;
r.INL_LSB=(upper-polyval(p,k+0.5))/p(1);
r.histogram=H; r.totalSamples=total; r.method=string(method);
r.testedCodeRange=[first,last]; r.observedCodeRange=[lo,hi];
r.testedCoverageFraction=numel(k)/L;
r.zeroCountCodes=k(H(k+1)==0);
idealLower=max(-1,min(1,polyval(p,k-0.5)));
idealUpper=max(-1,min(1,polyval(p,k+0.5)));
expected=total*(asin(idealUpper)-asin(idealLower))/pi;
r.minimumExpectedHits=min(expected);
r.statisticsAdequate=r.minimumExpectedHits>=c.linearityMinExpectedHits;
r.maxAbsDNL=max(abs(r.DNL_LSB)); r.maxAbsINL=max(abs(r.INL_LSB));
fprintf('%g samples; codes %d to %d; %d empty codes INSIDE tested range.\n',...
    total,first,last,numel(r.zeroCountCodes));
fprintf('Minimum ideal expected hits/code: %.2f. Target %.2f is a quality check, not a lab requirement.\n',...
    r.minimumExpectedHits,c.linearityMinExpectedHits);
if ~r.statisticsAdequate
    warning('lab2:Statistics','Collect more samples before interpreting individual code widths.');
end
if strlength(string(outDir))>0
    if ~isfolder(outDir), mkdir(outDir); end
    fig=figure('Name','Lab 2 sine histogram linearity','Color','w'); tiledlayout(2,1);
    nexttile; plot(k,r.DNL_LSB); grid on; ylabel('DNL (LSB)'); xlabel('Code');
    nexttile; plot(k,r.INL_LSB); grid on; ylabel('INL (LSB)'); xlabel('Code');
    exportgraphics(fig,fullfile(outDir,'linearity.png'),'Resolution',180);
    writetable(table(k,r.DNL_LSB,r.INL_LSB,'VariableNames',{'Code','DNL_LSB','INL_LSB'}),...
        fullfile(outDir,'linearity.csv'));
    save(fullfile(outDir,'linearity.mat'),'r','c');
end
end
