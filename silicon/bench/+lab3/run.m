function folder = run(page,c)
% Execute the stimulus, acquisition and outputs for one lab-report page.
switch page
    case 2, targets = 2000;
    case 3, targets = 249000;
    case 4, targets = c.sweepHz;
    case 6, targets = c.histToneHz;
    otherwise, error('Unknown report page.');
end
validateattributes(targets,{'numeric'},{'vector','positive','finite','nonempty','increasing'});
assert(any(c.captureMode==["dslogic","manual"]),'Choose c.captureMode = "dslogic" or "manual".');
resume = strlength(c.resumeFolder)>0;
if resume
    assert(page==4,'Resume applies to Page 4 only.');
    folder = c.resumeFolder;
    prior = load(fullfile(folder,'settings.mat'));
    assert(prior.page==page,'Incorrect report page for resume.');
    if isnan(c.delayNs), c.delayNs = prior.c.delayNs; end
    assert(isequaln(rmfield(c,'resumeFolder'),rmfield(prior.c,'resumeFolder')), ...
        'Settings differ from the saved run. Start a new run for a different setup.');
end
c = lab3.timing(c);
if ~resume
    if ~isfolder(c.outputRoot), mkdir(c.outputRoot); end
    [~,tag] = fileparts(tempname(c.outputRoot));
    stamp = string(datetime('now','Format','yyyyMMdd_HHmmss'));
    folder = fullfile(c.outputRoot,sprintf('P%d_%s_%s',page,stamp,tag));
    mkdir(folder);
    save(fullfile(folder,'settings.mat'),'c','page');
end
fprintf('Run folder: %s\n',folder);
summaryFile = fullfile(folder,'summary.csv');
rows = table;
done = [];
lastFs = NaN;
if resume && isfile(summaryFile)
    rows = readtable(summaryFile,'TextType','string');
    done = rows.Requested_Hz;
    lastFs = rows.Fs_Sps(1);
end
if c.captureMode=="dslogic"
    validateattributes(c.dslogicMinSeconds,{'numeric'},{'scalar','finite','positive'});
    validateattributes(c.dslogicLinearitySeconds,{'numeric'},{'scalar','finite','positive'});
    lab3.captureDslogic(c,c.dslogicMinSeconds,"",fullfile(folder,'dslogic_check.log'));
end
[v,identity] = lab3.openFG(c.generator);
idFile = fullfile(folder,'generator_id.txt');
if resume && isfile(idFile)
    assert(strcmp(strtrim(fileread(idFile)),identity),'Generator identity differs from prior run.');
end
guard = onCleanup(@() lab3.off(v));
writelines(identity,idFile);
first = true;
for k = 1:numel(targets)
    target = targets(k);
    if any(abs(done-target)<=target*1e-10), continue; end
    clock = c.clockHz;
    tone = target;
    point = fullfile(folder,sprintf('%02d_%.9gHz',k,target));
    if isfolder(point)
        [~,tag] = fileparts(tempname(folder));
        point = point+"_"+tag;
    end
    mkdir(point);
    fprintf('\nPage %d | point %d / %d\n',page,k,numel(targets));
    state = lab3.generator(v,c,tone,clock,first);
    first = false;
    save(fullfile(point,'stimulus.mat'),'state','target');
    raw = acquireCsv(page,point,tone,clock/c.clockPerConversion,c);
    [samples,d] = lab3.decode(raw,c);
    writetable(samples,fullfile(point,'codes.csv'));
    save(fullfile(point,'decode.mat'),'d');
    assert(d.nearTransitions==0, ...
        'Read time is within one DSView tick of a bus transition. Recheck c.delayNs and replay the CSV.');
    if isfinite(d.clockHz)
        assert(abs(d.clockHz/state.clockHz-1)<=0.02, ...
            'Measured D10 %.8g Hz differs from generator CH2 %.8g Hz.',d.clockHz,state.clockHz);
    end
    if page==4 && isfinite(lastFs)
        assert(abs(d.fsHz/lastFs-1)<0.01,'ADC sampling rate changed during the input sweep.');
    end
    if isnan(lastFs), lastFs = d.fsHz; end
    row = lab3.report(page,samples,d,tone,c,point);
    if isempty(rows), rows = row; else, rows = [rows;row]; end %#ok<AGROW>
    tmpFile = fullfile(folder,'summary_next.csv');
    writetable(rows,tmpFile);
    [ok,msg] = movefile(tmpFile,summaryFile,'f');
    assert(ok,'%s',msg);
    if page==4, lab3.plotSweep(page,rows,folder); end
end
clear guard
fprintf('Results: %s\n',folder);
end

function raw = acquireCsv(page,point,tone,expectedFs,c)
if page==6
    secondsToCapture = max(16/tone,c.histMinCodes/expectedFs);
    fprintf('Capture >=%d conversions with dense sine phase coverage. Minimum %.4g ms.\n', ...
        c.histMinCodes,1e3*secondsToCapture);
else
    secondsToCapture = max(32/tone,4096/expectedFs);
    fprintf('Capture >=16 input periods and 1024 conversions. Aim for at least %.4g ms.\n', ...
        1e3*secondsToCapture);
end
raw = fullfile(point,'capture.csv');
if c.captureMode=="dslogic"
    secondsToCapture = max(secondsToCapture+4/expectedFs,c.dslogicMinSeconds);
    if page==6, secondsToCapture = max(secondsToCapture,c.dslogicLinearitySeconds); end
    fprintf('DSLogic auto capture: %.4g ms.\n',1e3*secondsToCapture);
    lab3.captureDslogic(c,secondsToCapture,raw,fullfile(point,'capture.log'));
    return
end
started = datetime('now');
fprintf('Record NEW data. Export the DSView Time(s) waveform CSV to:\n%s\n',raw);
chosen = strip(string(input('Press Enter after export, or paste the new CSV path (Ctrl+C stops): ','s')));
if strlength(chosen)>0
    chosen = strip(chosen,'both','"');
    assert(isfile(chosen),'Cannot find %s',chosen);
    if ~strcmpi(chosen,raw)
        assert(~isfile(raw),'Two capture files supplied. Pick the intended file with replay_capture.');
        info = dir(chosen);
        assert(datetime(info.datenum,'ConvertFrom','datenum')>=started-seconds(2), ...
            'This file predates the point. Capture a fresh waveform or use replay_capture.');
        [ok,msg] = copyfile(chosen,raw);
        assert(ok,'%s',msg);
    end
end
assert(isfile(raw),'Missing %s.',raw);
end
