function lab2_analyze_afg_collection(runDir, psiDir)
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'shared_matlab'),'-begin');
lab2_analyze_hist_collection(runDir);
c=lab2_config();
T=readtable(fullfile(runDir,'capture_log.csv'),'TextType','string');
assert(height(T)==49 && numel(unique(T.sha256))==49,'Expected 49 distinct AFG records.');
assert(all(T.rail_hits==0),'Some saved records contain rail codes.');
assert(all(abs(T.frequency_hz-2002.716064)<1),'Unexpected AFG frequency.');
r=lab2_plot_record(fullfile(runDir,T.file(1)),c,2002.716064,fullfile(runDir,'single_record'));
writetable(struct2table(r),fullfile(runDir,'single_record','spectrum_summary.csv'));
if nargin < 2, return; end
A=load(fullfile(runDir,'analysis','linearity.mat'));
P=load(fullfile(psiDir,'analysis','linearity.mat'));
ar=A.r; pr=P.r;
source=["TI PSI";"Tektronix AFG3022C"];
samples=[pr.totalSamples;ar.totalSamples];
firstCode=[pr.testedCodeRange(1);ar.testedCodeRange(1)];
lastCode=[pr.testedCodeRange(2);ar.testedCodeRange(2)];
maxAbsDNL=[pr.maxAbsDNL;ar.maxAbsDNL];
maxAbsINL=[pr.maxAbsINL;ar.maxAbsINL];
minimumExpectedHits=[pr.minimumExpectedHits;ar.minimumExpectedHits];
emptyTestedCodes=[numel(pr.zeroCountCodes);numel(ar.zeroCountCodes)];
comparison=table(source,samples,firstCode,lastCode,maxAbsDNL,maxAbsINL,minimumExpectedHits,emptyTestedCodes);
writetable(comparison,fullfile(runDir,'analysis','PSI_AFG_comparison.csv'));
fig=figure('Visible','off','Color','w','Position',[50 50 1300 850]);
tiledlayout(2,1,'TileSpacing','compact');
nexttile; plot(pr.code,pr.DNL_LSB,'DisplayName','TI PSI'); hold on;
plot(ar.code,ar.DNL_LSB,'DisplayName','AFG'); grid on;
xlabel('ADC code'); ylabel('DNL (LSB)'); legend('Location','best');
title('Same 12,845,056 samples per source; sine-histogram DNL');
nexttile; plot(pr.code,pr.INL_LSB,'DisplayName','TI PSI'); hold on;
plot(ar.code,ar.INL_LSB,'DisplayName','AFG'); grid on;
xlabel('ADC code'); ylabel('INL (LSB)'); legend('Location','best');
title('Best-fit INL on each tested range; includes signal-source effects');
exportgraphics(fig,fullfile(runDir,'analysis','PSI_AFG_comparison.png'),'Resolution',160);
save(fullfile(runDir,'analysis','PSI_AFG_comparison.mat'),'comparison','ar','pr');
disp(comparison);
close all;
end
