function plotSweep(page,T,folder)
assert(page==4,'Use page5_power_sweep for power measurements.');
fig = figure('Visible','off','Color','w');
guard = onCleanup(@() close(fig));
T = sortrows(T,'Requested_Hz');
semilogx(T.Fundamental_Hz,[T.SNR_dB,T.SFDR_dBc,T.SNDR_dB],'.-','MarkerSize',11);
xlabel('Measured input frequency (Hz)'); ylabel('Dynamic metric (dB)');
legend('SNR','SFDR','SNDR','Location','best'); grid on;
lab3.savePlot(fig,folder,'sweep');
end
