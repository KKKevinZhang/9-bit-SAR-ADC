function folder = replay_capture(file,page,tone,c)
% Offline, without VISA: replay_capture("capture.csv",2,2000).
if nargin<1 || strlength(file)==0
    [name,path] = uigetfile('*.csv','Select DSView logic waveform');
    assert(~isequal(name,0),'Cancelled.');
    file = fullfile(path,name);
end
if nargin<2, page = 2; end
if nargin<4
    if page==0, c=lab3_config(4); else, c=lab3_config(page); end
end
if nargin<3
    switch page
        case 2, tone = 2e3;
        case 3, tone = 249e3;
        case 6, tone = c.histToneHz;
        case 0, tone = NaN;
        otherwise, error('Specify the actual input tone.');
    end
end
assert(ismember(page,[0 2 3 4 6]),'Use 0 for decode only or 2, 3, 4, 6 for analysis.');
c = lab3.timing(c);
[s,d] = lab3.decode(file,c);
if ~isfolder(c.outputRoot), mkdir(c.outputRoot); end
folder = tempname(c.outputRoot);
mkdir(folder);
save(fullfile(folder,'source.mat'),'file','page','tone','c','d');
writetable(s,fullfile(folder,'codes.csv'));
fprintf('Replay results: %s\n',folder);
if page==0
    lab3.plotCodes(s,d,folder);
else
    assert(d.nearTransitions==0,'Read is near a bus transition. Inspect timing and change c.delayNs.');
    lab3.report(page,s,d,tone,c,folder);
end
end
