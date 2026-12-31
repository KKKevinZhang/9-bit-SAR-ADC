function lab2_analyze_hist_collection(runDir)
addpath(fileparts(mfilename('fullpath')),'-begin');
set(groot,'defaultFigureVisible','off');
c=lab2_config();
T=readtable(fullfile(runDir,'capture_log.csv'),'TextType','string');
assert(numel(unique(T.sha256))==height(T),'Duplicate records in capture log.');
assert(all(T.samples==c.N),'Unexpected record length.');
files=fullfile(string(runDir),T.file);
outDir=fullfile(runDir,'analysis');
if ~isfolder(outDir), mkdir(outDir); end
counts=unique([8 16 32 64 128 160 height(T)]);
counts=counts(counts<=height(T));
R=cell(size(counts));
for j=1:numel(counts)
    R{j}=lab2_linearity(files(1:counts(j)),c,"bestfit");
end
for j=1:numel(counts)
    q=R{j};
    stats(j).records=counts(j);
    stats(j).samples=q.totalSamples;
    stats(j).firstCode=q.testedCodeRange(1);
    stats(j).lastCode=q.testedCodeRange(2);
    stats(j).minimumExpectedHits=q.minimumExpectedHits;
    stats(j).emptyTestedCodes=numel(q.zeroCountCodes);
    stats(j).maxAbsDNL=q.maxAbsDNL;
    stats(j).maxAbsINL=q.maxAbsINL;
    stats(j).RMS_DNL_change=NaN;
    stats(j).RMS_INL_change=NaN;
    if j>1
        [~,ia,ib]=intersect(q.code,R{j-1}.code);
        stats(j).RMS_DNL_change=sqrt(mean((q.DNL_LSB(ia)-R{j-1}.DNL_LSB(ib)).^2));
        stats(j).RMS_INL_change=sqrt(mean((q.INL_LSB(ia)-R{j-1}.INL_LSB(ib)).^2));
    end
end
summary=struct2table(stats);
writetable(summary,fullfile(outDir,'convergence_summary.csv'));
result=lab2_linearity(files,c,"bestfit",outDir);
fig=figure('Visible','off','Color','w','Position',[50 50 1300 850]);
tiledlayout(2,1,'TileSpacing','compact');
nexttile; hold on;
for j=1:numel(counts)
    plot(R{j}.code,R{j}.DNL_LSB,'DisplayName',sprintf('%d records',counts(j)));
end
grid on; xlabel('ADC code'); ylabel('DNL (LSB)'); legend('Location','best');
title('Sine histogram: statistical variation decreases with more new records');
nexttile; hold on;
for j=1:numel(counts)
    plot(R{j}.code,R{j}.INL_LSB,'DisplayName',sprintf('%d records',counts(j)));
end
grid on; xlabel('ADC code'); ylabel('INL (LSB)'); legend('Location','best');
title('Best-fit INL on the tested code range; includes source and measurement effects');
exportgraphics(fig,fullfile(outDir,'convergence.png'),'Resolution',160);
save(fullfile(outDir,'convergence.mat'),'R','counts','summary','result','c','T');
disp(summary);
fprintf('ANALYSIS_COMPLETE: %d unique records, %d samples\n',height(T),sum(T.samples));
close all;
end
