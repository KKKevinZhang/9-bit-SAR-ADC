function [T,summary] = linearity(x,allowPartial)
% Sine CDF with an endpoint fit to two measured transitions.
if nargin<2, allowPartial = false; end
n = accumarray(double(x(:))+1,1,[512,1]);
first = find(n,1,'first')-1;
last = find(n,1,'last')-1;
assert(~isempty(first) && last-first>=3,'Too few observed codes for a linearity estimate.');
fullScale = first==0 && last==511;
assert(fullScale || allowPartial, ...
    'Full-scale DNL/INL needs counts in codes 0 and 511. See c.allowPartialLinearity.');
cdf = cumsum(n)/sum(n);
thresholds = -cos(pi*cdf(first+1:last)); % T_(first+1) through T_last
lsb = (thresholds(end)-thresholds(1))/(last-first-1);
assert(lsb>0,'Degenerate transfer.');
inl = (thresholds-thresholds(1))/lsb-(0:last-first-1)';
dnl = diff(thresholds)/lsb-1;
allDnl = NaN(512,1);
allInl = allDnl;
allDnl(first+2:last) = dnl;
allInl(first+2:last+1) = inl;
T = table((0:511)',n,allDnl,allInl, ...
    'VariableNames',{'Code','Count','DNL_LSB','INL_at_lower_transition_LSB'});
summary = table(sum(n),nnz(n(first+2:last)==0),min(dnl),max(dnl),min(inl),max(inl), ...
    first,last,fullScale,'VariableNames', ...
    {'N','ZeroCountInterior','DNLmin','DNLmax','INLmin','INLmax','FirstCode','LastCode','FullScale'});
end
