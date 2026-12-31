function lab2_analyze_afg_20k(runDir)
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'shared_matlab'),'-begin');
set(groot,'defaultFigureVisible','off'); c=lab2_config();
[codes,v]=lab2_read_bin(fullfile(runDir,'AFG_20kHz.bin'),c,c.N);
[r,s]=lab2_analyze(codes,c,20000);
assert(r.frequencyValid && r.railHits==0,'Frequency or clipping check failed.');
outDir=fullfile(runDir,'analysis'); if ~isfolder(outDir),mkdir(outDir);end
r.generatorFrequencyHz=20000;r.generatorVpp=4.9;r.generatorOffsetV=2.5;
r.minimumV=min(v);r.maximumV=max(v);
writetable(struct2table(r),fullfile(outDir,'summary.csv'));
fundamentalPower=sum(s.powerV2(s.fundamentalMask));
harmonic=c.harmonics(:);frequencyHz=s.harmonicHz(:);
level_dBc=10*log10(s.harmonicPowerV2(:)/fundamentalPower);
H=table(harmonic,frequencyHz,level_dBc);
writetable(H,fullfile(outDir,'harmonics.csv'));
fig=figure('Color','w','Position',[50 50 1200 880]);
tiledlayout(2,1,'TileSpacing','compact','Padding','compact');
nexttile;n=ceil(3*c.fs/r.frequencyHz);
plot((0:n-1)/c.fs*1e6,v(1:n),'.-');grid on;
xlabel('Time (microseconds)');ylabel('ADC input (V)');
title(sprintf('AFG 20 kHz: %.4f Vpp at ADC, mean %.4f V; no rail codes',r.inputVpp,r.offsetV));
nexttile;plot(s.frequencyHz/1000,s.power_dBFS);grid on;hold on;
xlim([0 120]);ylim([-170 0]);
xline(r.frequencyHz/1000,':','H1','LabelOrientation','horizontal');
for j=1:4
    xline(s.harmonicHz(j)/1000,':',sprintf('H%d %.1f dBc',c.harmonics(j),level_dBc(j)),...
        'LabelOrientation','horizontal');
end
xlabel('Frequency (kHz)');ylabel('Bin power (dBFS)');
title(sprintf('SNR %.3f | SNDR %.3f | THD %.4g%% | SFDR %.3f dBc',r.SNR_dB,r.SNDR_dB,r.THD_pct,r.SFDR_dBc));
sgtitle(sprintf('Source: sine, 20 kHz, 4.9 Vpp, 2.5 V offset, High-Z | ADC: %.3f dBFS',r.input_dBFS));
exportgraphics(fig,fullfile(outDir,'AFG_20kHz_spectrum.png'),'Resolution',180);
savefig(fig,fullfile(outDir,'AFG_20kHz_spectrum.fig'));
save(fullfile(outDir,'AFG_20kHz_analysis.mat'),'r','s','c','H');
disp(struct2table(r));disp(H);
fprintf('AFG_20KHZ_ANALYSIS_COMPLETE\n');close all;
end
