function row = report(page,s,d,tone,c,folder)
% Convert one decoded ADC record to the page's CSV and figures.
if page==6
    assert(d.n>=c.histMinCodes && d.n*tone/d.fsHz>=16,'Need a longer histogram capture.');
    assert(tone>0 && tone<d.fsHz/2,'Histogram tone must be below Nyquist.');
    phases = sort(mod((0:d.n-1)'*(tone/d.fsHz),1));
    gap = max(diff([phases;phases(1)+1]));
    assert(gap<1/512, ...
        'Too few distinct sine phases. Check actual tone, use a nearby frequency or extend capture.');
    [T,row] = lab3.linearity(s.Code,c.allowPartialLinearity);
    row.Fs_Sps = d.fsHz;
    row.Tone_Hz = tone;
    row.MaxPhaseGap_cycles = gap;
    writetable(T,fullfile(folder,'linearity.csv'));
    drawLinearity(T,row,folder);
else
    [row,h,f,peakRelative,dbfs] = lab3.spectrum(s.Code,d.fsHz,tone,c.maxHarmonic);
    row.EndpointHits = d.railHits;
    writetable(h,fullfile(folder,'harmonics.csv'));
    writetable(table(f,peakRelative,dbfs,'VariableNames', ...
        {'Frequency_Hz','PeakRelative_dBc','BinPower_dBFS'}),fullfile(folder,'spectrum.csv'));
    if ismember(page,[2 3]), lab3.plotSpectrum(page,s,row,h,f,dbfs,folder); end
end
row.Clock_Hz = d.clockHz;
row.Delay_ns = d.delayNs;
row.ValidCodes = d.n;
row.CodeMin = d.minCode;
row.CodeMax = d.maxCode;
row.ShortEocPulses = d.shortPulses;
disp(row);
writetable(row,fullfile(folder,'metrics.csv'));
end

function drawLinearity(T,m,folder)
fig = figure('Visible','off','Color','w');
guard = onCleanup(@() close(fig));
tiles = tiledlayout(fig,2,1,'Padding','compact','TileSpacing','compact');
if m.FullScale
    title(tiles,'ADC Linearity');
else
    title(tiles,sprintf('ADC Linearity (local fit, observed codes %d-%d)',m.FirstCode,m.LastCode));
end
ax = nexttile(tiles);
plot(ax,T.Code,T.DNL_LSB,'Color',[0 0.447 0.741]);
grid(ax,'on'); box(ax,'on'); xlim(ax,[0 511]);
ylabel(ax,'DNL (LSB)'); xlabel(ax,'Output code');
ax = nexttile(tiles);
plot(ax,T.Code,T.INL_at_lower_transition_LSB,'Color',[0 0.447 0.741]);
grid(ax,'on'); box(ax,'on'); xlim(ax,[0 511]);
ylabel(ax,'INL (LSB)'); xlabel(ax,'Transition into code');
lab3.savePlot(fig,folder,'linearity');
end
