function lab2_plot_sweep(T,outDir)
if ischar(T)||isstring(T), T=readtable(T); end
if nargin<2, outDir=pwd; end
if ~isfolder(outDir), mkdir(outDir); end
fig=figure('Name','Lab 2 sweep','Color','w'); tiledlayout(3,1);
nexttile;
semilogx(T.requestedHz,T.SNR_dB,'o-',T.requestedHz,T.SNDR_dB,'s-');
grid on; xlabel('Input frequency (Hz)'); ylabel('dB'); legend('SNR','SNDR');
nexttile;
semilogx(T.requestedHz,T.input_dBFS,'o-'); grid on;
xlabel('Input frequency (Hz)'); ylabel('ADC input (dBFS)');
nexttile;
keep=T.requestedHz<=20000;
semilogx(T.requestedHz(keep),T.SFDR_dBc(keep),'o-'); grid on;
xlabel('Input frequency (Hz)'); ylabel('SFDR (dBc)');
exportgraphics(fig,fullfile(outDir,'sweep.png'),'Resolution',180);
end
