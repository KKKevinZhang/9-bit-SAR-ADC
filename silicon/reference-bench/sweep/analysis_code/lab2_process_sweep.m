function summary = lab2_process_sweep(runDir)
if nargin<1 || strlength(string(runDir))==0
    runDir=uigetdir(pwd,'Select a real starter Data run folder');
    assert(~isequal(runDir,0),'lab2:Cancelled','No folder selected.');
end
logPath=fullfile(runDir,'capture_log.csv');
assert(isfile(logPath),'lab2:Log','No capture_log.csv found in this folder.');
T=readtable(logPath,'TextType','string');
assert(height(T)>0,'lab2:Log','Capture log is empty.');
saved=load(fullfile(runDir,'settings.mat'),'settings');
c=lab2_config();
c.fs=saved.settings.fs; c.N=saved.settings.N; c.vref=saved.settings.vref;
c.bandHz=[0,c.fs/2]; c.frequencyToleranceHz=2*c.fs/c.N;
rows=struct([]);
for j=1:height(T)
    path=string(T.file(j));
    if ~isfile(path)
        [~,name,extension]=fileparts(path);
        path=fullfile(runDir,name+extension);
    end
    codes=lab2_read_bin(path,c,c.N);
    r=lab2_analyze(codes,c,T.requestedHz(j));
    assert(r.frequencyValid,'lab2:Frequency','Tone mismatch in %s',path);
    r.requestedHz=T.requestedHz(j);
    r.generatorVpp=T.amplitudeVpp(j); r.generatorOffsetV=T.offsetV(j);
    r.file=string(path);
    if j==1
        rows=r;
    else
        rows(j)=orderfields(r,rows(1)); %#ok<AGROW>
    end
end
summary=struct2table(rows);
outDir=fullfile(runDir,'analysis');
if ~isfolder(outDir), mkdir(outDir); end
writetable(summary,fullfile(outDir,'analysis_summary.csv'));
save(fullfile(outDir,'analysis.mat'),'summary','c');
lab2_plot_sweep(summary,outDir);
if any(summary.harmonicOverlap)
    warning('lab2:HarmonicOverlap',...
        'Some harmonics alias onto DC/fundamental (e.g. 250 kHz at fs=1 MHz). SNR/THD are NaN for those records.');
end
fprintf('Analysis saved to %s\n',outDir);
end
