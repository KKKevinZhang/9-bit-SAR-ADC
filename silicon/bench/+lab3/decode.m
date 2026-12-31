function [samples,d] = decode(file,c)
% Decode compressed or full-state DSView logic CSV using measured EOC edges.
[f,msg] = fopen(file,'rt','n','UTF-8');
assert(f~=-1,'%s',msg);
cleanup = onCleanup(@() fclose(f));

rate = NaN;
while true
    line = fgetl(f);
    assert(ischar(line),'CSV has no waveform header.');
    line = strtrim(erase(line,char(65279)));

    if isempty(line), continue; end
    if ~startsWith(line,{';','#'}), break; end
    tok = regexpi(line,'sample\s*rate\s*:\s*([\d.]+)\s*([kmg]?)\s*(?:hz|sa/s|s/s)', ...
        'tokens','once');
    if ~isempty(tok)
        prefixes = {'','k','m','g'};
        rate = str2double(tok{1})*1000^(find(strcmpi(prefixes,tok{2}),1)-1);
    end
end
if isnan(rate), rate = c.logicRateHz; end
validateattributes(rate,{'numeric'},{'scalar','finite','positive'}, ...
    'decode','DSView sample rate (set c.logicRateHz if absent)');
if isfinite(c.logicRateHz)
    assert(abs(rate/c.logicRateHz-1)<0.001,'DSView rate conflicts with c.logicRateHz.');
end

names = strip(erase(split(string(line),','),'"'));
keys = channelKey(names);
selected = [c.bitsLSBfirst(:); string(c.eoc)];
useClock = strlength(c.clock)>0;
if useClock, selected = [selected; string(c.clock)]; end
wanted = channelKey(selected);
assert(numel(wanted)==10+useClock && numel(unique(wanted))==numel(wanted), ...
    'Map nine distinct data bits, EOC, and (when enabled) CLK.');
cols = zeros(1,numel(wanted));
for j = 1:numel(wanted)
    mask = keys==wanted(j);
    assert(nnz(mask)==1,'Missing or duplicate channel %s. Header: %s', ...
        wanted(j),strjoin(names,', '));
    cols(j) = find(mask);
end
timeName = lower(erase(names,' '));
timeName = replace(timeName,[string(char(181)),string(char(956))],"u");
units = ["s","ms","us","ns"];
scales = [1,1e-3,1e-6,1e-9];
timeCol = [];
scale = 1;
for k = 1:4
    matches = ismember(timeName,["time("+units(k)+")","time["+units(k)+"]","time_"+units(k)]);
    if k==1, matches = matches | timeName=="time"; end
    if any(matches)
        timeCol = [timeCol; find(matches)]; %#ok<AGROW>
        scale = scales(k);
    end
end
assert(isscalar(timeCol),'Expected one Time(s) waveform column.');
colsForRead = sort([timeCol,cols]);
format = repmat("%*f",1,numel(names));
format(colsForRead) = "%f";
[~,position] = ismember([timeCol,cols],colsForRead);
timeParts = {};
wordParts = {};
weights = (2.^(0:numel(cols)-1))';
while ~feof(f)
    block = textscan(f,char(join(format,'')),250000,'Delimiter',',', ...
        'CollectOutput',true,'ReturnOnError',false,'EmptyValue',NaN);
    a = block{1};
    if isempty(a)
        assert(feof(f),'Unexpected content in waveform body.');
        break
    end
    assert(size(a,2)==numel(position),'Incomplete waveform columns.');
    timeParts{end+1,1} = a(:,position(1))*scale; %#ok<AGROW>
    logic = a(:,position(2:end));
    assert(all(logic==0 | logic==1,'all'),'Selected logic states must be explicit 0 or 1.');
    wordParts{end+1,1} = uint16(logic*weights); %#ok<AGROW>
end
clear cleanup
t = vertcat(timeParts{:});
packed = vertcat(wordParts{:});
clear timeParts wordParts a logic block
assert(numel(t)>2 && all(isfinite(t)) && all(diff(t)>0), ...
    'Timestamps must increase. Check CSV units and precision.');
tick = round((t-t(1))*rate);
assert(all(diff(tick)>0) && max(abs((t-t(1))*rate-tick))<0.35, ...
    'CSV time resolution and DSView rate disagree.');
eoc = double(bitget(packed,10));
eocRise = find(diff(eoc)==1)+1;
eocFall = find(diff(eoc)==-1)+1;
validateattributes(c.minEocHighTicks,{'numeric'},{'scalar','integer','positive'});
validateattributes(c.delayNs,{'numeric'},{'scalar','finite'});
assert(any(c.edge==["rising","falling"]),'Select rising or falling EOC.');
d = struct('logicRateHz',rate,'clockHz',NaN,'clockRises',0,'missingCycles',0, ...
    'duplicateCycles',0,'shortPulses',0,'outOfClockPulses',0,'boundaryPulses',0, ...
    'minEocWidthNs',NaN,'maxEocWidthNs',NaN, ...
    'eocAfterClockMinNs',NaN,'eocAfterClockMaxNs',NaN);
delay = round(c.delayNs*1e-9*rate);

if useClock
    assert(c.edge=="falling",'CLK-qualified capture uses falling EOC. For legacy replay, set c.clock="".');
    validateattributes(c.clockPerConversion,{'numeric'},{'scalar','integer','positive'});
    clk = double(bitget(packed,11));
    clkRise = tick(find(diff(clk)==1)+1);
    clkPeriod = diff(clkRise);
    assert(numel(clkRise)>=16,'Fewer than 16 CLK edges. Check D10 and record length.');
    d.clockRises = numel(clkRise);
    d.clockHz = rate/mean(clkPeriod);
    assert(mean(clkPeriod)>=4 && all(abs(clkPeriod-mean(clkPeriod))<=max(2,0.02*mean(clkPeriod))), ...
        'CLK is irregular or undersampled. Check D10, threshold and DSView sample rate.');
    assert(~isempty(eocRise) && ~isempty(eocFall),'The capture must include both EOC transitions.');
    allFall = tick(eocFall);
    cycle = discretize(allFall,[clkRise;Inf]);
    prevRise = discretize(allFall,[tick(eocRise);Inf]);
    completeHigh = numel(clkRise)-double(clk(end)==1);
    inHigh = clk(eocFall)==1;
    eligible = inHigh & ~isnan(cycle);
    first = 1 + double(any(eligible & cycle==1 & isnan(prevRise)));
    d.outOfClockPulses = nnz(~inHigh);
    d.boundaryPulses = nnz(inHigh & (~eligible | isnan(prevRise))) + double(eoc(end)==1);
    paired = eligible & ~isnan(prevRise) & cycle>=first;
    fallRows = eocFall(paired);
    pairs = eocRise(prevRise(paired));
    periodsHigh = tick(fallRows)-tick(pairs);
    keep = periodsHigh>=c.minEocHighTicks;
    d.shortPulses = nnz(~keep);
    ix = fallRows(keep);
    cycleValid = cycle(paired);
    cycleValid = cycleValid(keep);
    d.duplicateCycles = nnz(diff(cycleValid)==0);
    assert(numel(ix)>=16, ...
        'Only %d qualified EOCs. Check D9/D10, CLK-high timing and short-pulse threshold.',numel(ix));
    stride = c.clockPerConversion;
    expectedCycles = (cycleValid(1):stride:cycleValid(end))';
    d.missingCycles = nnz(~ismember(expectedCycles,cycleValid));
    offStride = nnz(~ismember(cycleValid,expectedCycles));
    edgeGap = max([cycleValid(1)-first,completeHigh-cycleValid(end),0]);
    assert(d.missingCycles==0 && d.duplicateCycles==0 && offStride==0 && edgeGap<stride, ...
        ['EOC / CLK mismatch. Missing scheduled EOCs: %d; extra EOCs on same cycle: %d; ' ...
         'off-stride events: %d; unsampled CLK cycles at boundary: %d. Check probes or clockPerConversion.'], ...
        d.missingCycles,d.duplicateCycles,offStride,edgeGap);
    widths = periodsHigh(keep)/rate*1e9;
    d.minEocWidthNs = min(widths);
    d.maxEocWidthNs = max(widths);
    phases = (tick(ix)-clkRise(cycleValid))/rate*1e9;
    d.eocAfterClockMinNs = min(phases);
    d.eocAfterClockMaxNs = max(phases);
    q = tick(ix)+delay;
    assert(all(q>=tick(pairs(keep)) & q<tick(ix)), ...
        'Read offset leaves the corresponding EOC-high pulse. Choose a stable negative c.delayNs.');
else
    if c.edge=="rising", ix = eocRise; else, ix = eocFall; end
    assert(numel(ix)>=16,'Fewer than 16 EOC edges.');
    q = tick(ix)+delay;
    inside = q>=tick(1) & q<=tick(end);
    d.boundaryPulses = nnz(~inside);
    q = q(inside);
    ix = ix(inside);
end

assert(numel(ix)>=16,'Fewer than 16 usable EOC events.');
periods = diff(tick(ix));
avg = mean(periods);
tickTolerance = 2+2*useClock;
assert(avg>=4 && all(abs(periods-avg)<=max(tickTolerance,0.02*avg)), ...
    'EOC timing is irregular. Inspect missed edges, outliers or undersampling.');
assert(abs(delay)<min(periods),'Read offset reaches another conversion.');
d.fsHz = rate/avg;
d.maxPeriodErrorNs = max(abs(periods-avg))/rate*1e9;
if isfinite(c.expectedFs)
    assert(abs(d.fsHz/c.expectedFs-1)<=0.02, ...
        'EOC %.8g S/s differs from expected %.8g S/s.',d.fsHz,c.expectedFs);
end
raw = bitand(packed,uint16(511));
idx = discretize(q,[tick;Inf]); % each CSV row starts a new held logic state
codes = raw(idx);
switch c.encoding
    case "offset_binary"
    case "twos_complement", codes = bitxor(codes,uint16(256));
    otherwise, error('Unknown ADC encoding.');
end
changes = tick([false;diff(double(raw))~=0]);
d.nearTransitions = nnz(ismember(q,changes) | ismember(q-1,changes) | ismember(q+1,changes));
d.delayNs = 1e9*delay/rate;
d.minCode = min(codes);
d.maxCode = max(codes);
d.n = numel(codes);
d.railHits = nnz(codes==0 | codes==511);
samples = table(t(ix),double(codes),t(1)+q/rate, ...
    'VariableNames',{'EocTime_s','Code','ReadTime_s'});
fprintf(['%d codes | EOC %.9g S/s | CLK %.9g Hz | range %d..%d | read %.4g ns\n' ...
    'Short %d | outside CLK high %d | boundary %d | near data transitions %d\n'], ...
    d.n,d.fsHz,d.clockHz,d.minCode,d.maxCode,d.delayNs, ...
    d.shortPulses,d.outOfClockPulses,d.boundaryPulses,d.nearTransitions);
end

function key = channelKey(name)
key = regexprep(lower(erase(string(name),' ')),'^(?:d|ch|la|channel)?(\d+)$','d$1');
end
