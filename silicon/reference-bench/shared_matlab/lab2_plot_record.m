function r = lab2_plot_record(path,c,expectedHz,outDir)
if nargin<2, c=lab2_config(); end
if nargin<3, expectedHz=NaN; end
if nargin<4, outDir=""; end
[codes,v]=lab2_read_bin(path,c,[]);
[r,s]=lab2_analyze(codes,c,expectedHz);
fig=figure('Name','Lab 2 single record','Color','w');
tiledlayout(2,1);
nexttile; n=min(numel(v),max(1000,ceil(3*c.fs/max(r.frequencyHz,1))));
plot((0:n-1)/c.fs*1e3,v(1:n)); grid on;
xlabel('Time (ms)'); ylabel('ADC input (V)'); title('First three periods (approximately)');
nexttile; plot(s.frequencyHz/1e3,s.power_dBFS); grid on; hold on;
for j=1:numel(c.harmonics)
    xline(s.harmonicHz(j)/1e3,':',sprintf('H%d',c.harmonics(j)));
end
xlabel('Frequency (kHz)'); ylabel('Bin power (dBFS)');
title(sprintf('SNR %.2f | SNDR %.2f | SFDR %.2f dBc | THD %.4g%%',...
    r.SNR_dB,r.SNDR_dB,r.SFDR_dBc,r.THD_pct),'Interpreter','none');
disp(struct2table(r));
if contains(upper(string(path)),"SIMULATED")
    sgtitle('SIMULATED DATA - OFFLINE CHECK ONLY');
end
if strlength(string(outDir))>0
    if ~isfolder(outDir), mkdir(outDir); end
    exportgraphics(fig,fullfile(outDir,'record.png'),'Resolution',180);
    save(fullfile(outDir,'record_analysis.mat'),'r','s','c');
end
end
