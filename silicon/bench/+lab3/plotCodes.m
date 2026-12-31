function plotCodes(s,d,folder)
n=min(4096,height(s));
fig=figure('Name','Decoded ADC waveform','Visible','off');
guard=onCleanup(@() close(fig));
stairs((s.EocTime_s(1:n)-s.EocTime_s(1))*1e6,s.Code(1:n));
xlabel('Time from first EOC (us)'); ylabel('ADC code'); ylim([-5 516]); grid on;
title(sprintf('First %d codes | EOC %.7g S/s',n,d.fsHz));
lab3.savePlot(fig,folder,'waveform');
end
