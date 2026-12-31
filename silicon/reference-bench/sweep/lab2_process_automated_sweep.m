function lab2_process_automated_sweep(runDir, psiDir, afgDir)
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'shared_matlab'),'-begin');
addpath(fullfile(fileparts(mfilename('fullpath')),'analysis_code'),'-begin');
set(groot,'defaultFigureVisible','off');
settings=jsondecode(fileread(fullfile(runDir,'settings.json')));
save(fullfile(runDir,'settings.mat'),'settings');
S=lab2_process_sweep(runDir);
assert(height(S)==37,'Expected 36 required frequency points plus the 249 kHz comparison point.');
assert(all(S.railHits==0),'A record contains ADC rail codes.');
valid=~isnan(S.SNR_dB);
assert(all(S.SNR_dB(valid)>=S.SNDR_dB(valid)),'Inconsistent metric ordering.');
outDir=fullfile(runDir,'analysis');
S.supplemental=abs(S.requestedHz-249000)<.01;
writetable(S,fullfile(outDir,'analysis_summary.csv'));
writetable(S,fullfile(outDir,'Page5_data.csv'));
writetable(S(S.requestedHz<=20000.01,:),fullfile(outDir,'Page6_data.csv'));

fig=figure('Color','w','Position',[50 50 1200 850]);
tiledlayout(2,1,'TileSpacing','compact','Padding','compact');
nexttile;
semilogx(S.requestedHz/1000,S.SNR_dB,'o-','LineWidth',1.2,'DisplayName','SNR'); hold on;
semilogx(S.requestedHz/1000,S.SNDR_dB,'s-','LineWidth',1.2,'DisplayName','SNDR');
grid on; xlim([.1 250]); xticks([.1 1 10 100 250]);
xlabel('Generator frequency (kHz)'); ylabel('Ratio (dB)'); legend('Location','best');
title('Page 5: measured SNR and SNDR, 1 MSPS, 262,144 samples/record');
nexttile;
semilogx(S.requestedHz/1000,S.input_dBFS,'o-','LineWidth',1.2); grid on;
xlim([.1 250]); xticks([.1 1 10 100 250]);
xlabel('Generator frequency (kHz)'); ylabel('ADC input amplitude (dBFS)');
title(sprintf('AFG held at %.3f Vpp, %.3f V offset, High-Z; no filter compensation',settings.amplitudeVpp,settings.offsetV));
sgtitle({'100 Hz-250 kHz: 0.1-decade grid plus endpoints and a 249 kHz comparison point',...
    'At 250 kHz, H3/H5 alias onto the fundamental; SNR is unresolved (NaN). SNDR is retained.'},'FontSize',11);
exportgraphics(fig,fullfile(outDir,'Page5_SNR_SNDR_ADC_input.png'),'Resolution',180);
savefig(fig,fullfile(outDir,'Page5_SNR_SNDR_ADC_input.fig'));

fig=figure('Color','w','Position',[50 50 1200 650]);
keep=S.requestedHz<=20000.01;
semilogx(S.requestedHz(keep)/1000,S.SFDR_dBc(keep),'o-','LineWidth',1.3); grid on;
xlim([.1 20]); xticks([.1 .2 .5 1 2 5 10 20]);
xlabel('Generator frequency (kHz)'); ylabel('SFDR (dBc)');
title('Page 6: largest spur includes harmonics; 100 Hz-20 kHz, 10 points/decade plus endpoint');
subtitle(sprintf('Fixed AFG %.3f Vpp, %.3f V offset; same records as Page 5',settings.amplitudeVpp,settings.offsetV));
exportgraphics(fig,fullfile(outDir,'Page6_SFDR.png'),'Resolution',180);
savefig(fig,fullfile(outDir,'Page6_SFDR.fig'));

if nargin >= 3
c=lab2_config();
p=lab2_read_bin(fullfile(psiDir,'TI_PSI_2kHz_hist_001.bin'),c,c.N);
a=lab2_read_bin(fullfile(afgDir,'AFG_2kHz_hist_001.bin'),c,c.N);
rp=lab2_analyze(p,c,2000); ra=lab2_analyze(a,c,2002.716064);
source=["TI PSI";"Tektronix AFG3022C"];
frequencyHz=[rp.frequencyHz;ra.frequencyHz]; inputVpp=[rp.inputVpp;ra.inputVpp];
offsetV=[rp.offsetV;ra.offsetV]; input_dBFS=[rp.input_dBFS;ra.input_dBFS];
SNR_dB=[rp.SNR_dB;ra.SNR_dB]; SNDR_dB=[rp.SNDR_dB;ra.SNDR_dB];
THD_pct=[rp.THD_pct;ra.THD_pct]; SFDR_dBc=[rp.SFDR_dBc;ra.SFDR_dBc];
C=table(source,frequencyHz,inputVpp,offsetV,input_dBFS,SNR_dB,SNDR_dB,THD_pct,SFDR_dBc);
writetable(C,fullfile(outDir,'Page7_2kHz_source_comparison.csv'));
save(fullfile(outDir,'Page7_source_comparison.mat'),'C','rp','ra');
end
for expected=[100 20000 249000 250000]
    [~,j]=min(abs(S.requestedHz-expected));
    plot_record_detail(S.file(j),c,S.requestedHz(j),fullfile(outDir,sprintf('record_%gHz',expected)));
end
disp(S(:,{'requestedHz','frequencyHz','SNR_dB','SNDR_dB','SFDR_dBc','input_dBFS','harmonicOverlap'}));
if nargin >= 3, disp(C); end
fprintf('SWEEP_ANALYSIS_COMPLETE %s\n',outDir);
close all;
end

function plot_record_detail(path,c,expectedHz,outDir)
[codes,v]=lab2_read_bin(path,c,c.N);
[r,s]=lab2_analyze(codes,c,expectedHz);
if ~isfolder(outDir), mkdir(outDir); end
fig=figure('Color','w','Position',[50 50 1200 850]);
tiledlayout(2,1,'TileSpacing','compact','Padding','compact');
nexttile; n=min(numel(v),max(12,ceil(3*c.fs/r.frequencyHz)));
plot((0:n-1)/c.fs*1e6,v(1:n),'.-'); grid on;
xlabel('Time (microseconds)'); ylabel('ADC input (V)');
title(sprintf('%.6f Hz; approximately three periods; %.6f Vpp; mean %.6f V',r.frequencyHz,r.inputVpp,r.offsetV));
nexttile; plot(s.frequencyHz/1000,s.power_dBFS); grid on; hold on;
xlim([0 min(c.fs/2,6*r.frequencyHz)/1000]); xlabel('Frequency (kHz)'); ylabel('Bin power (dBFS)');
f=[r.frequencyHz,s.harmonicHz]; labels=["H1","H2","H3","H4","H5"];
bins=round(f/(c.fs/c.N)); ub=unique(bins); levels=["top","bottom","middle"];
for q=1:numel(ub)
    label=strjoin(labels(bins==ub(q)),',');
    xline(ub(q)*(c.fs/c.N)/1000,':',label,'LabelOrientation','horizontal',...
        'LabelVerticalAlignment',levels(mod(q-1,3)+1));
end
if r.harmonicOverlap
    title(sprintf('SNDR %.3f dB; SNR/THD unresolved: harmonics overlap DC/fundamental',r.SNDR_dB));
else
    title(sprintf('SNR %.3f | SNDR %.3f | THD %.4g%% | SFDR %.3f dBc',r.SNR_dB,r.SNDR_dB,r.THD_pct,r.SFDR_dBc));
end
exportgraphics(fig,fullfile(outDir,'record.png'),'Resolution',180);
savefig(fig,fullfile(outDir,'record.fig'));
save(fullfile(outDir,'record_analysis.mat'),'r','s','c');
close(fig);
end
