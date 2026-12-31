function plotSpectrum(page,s,m,h,f,dbfs,folder)
% Three stacked panels for Page 2 and Page 3, sized for slide insertion.
fig = figure('Visible','off','Color','w','Units','pixels','Position',[100 100 1280 720]);
guard = onCleanup(@() close(fig));
tiles = tiledlayout(fig,3,1,'Padding','compact','TileSpacing','compact');
blue = [0 0.447 0.741];
floorDb = -139;
ax1 = nexttile(tiles);
relativeTime = (s.ReadTime_s-s.ReadTime_s(1));
if page==2
    scale = 1e3;
    timeEnd = 1.5;
    timeLabel = 'Time (ms)';
    timeTicks = 0:0.25:1.5;
else
    scale = 1e6;
    timeEnd = 12;
    timeLabel = 'Time (us)';
    timeTicks = 0:2:12;
end
t = relativeTime*scale;
n = find(t>=timeEnd,1);
if isempty(n), n = numel(t); end
plot(ax1,t(1:n),s.Code(1:n),'Color',blue,'LineWidth',1.0);
title(ax1,sprintf('ADC Output Codes (%g kHz input, %.3f MS/s)',m.Requested_Hz/1e3,m.Fs_Sps/1e6));
xlabel(ax1,timeLabel); ylabel(ax1,'ADC code');
xlim(ax1,[0 timeEnd]); xticks(ax1,timeTicks);
ylim(ax1,[0 511]); yticks(ax1,[0 128 256 384 511]);

ax2 = nexttile(tiles);
fk = f/1e3;
nyquist = fk(end);
detailEnd = min(nyquist,1.1*m.Requested_Hz*min(10,max(h.Order))/1e3);
if page==2, detailEnd = min(nyquist,22); end
detail = fk<=detailEnd & dbfs>floorDb;
stem(ax2,fk(detail),dbfs(detail),'Marker','none','BaseValue',floorDb, ...
    'Color',blue,'LineWidth',0.45);
formatSpectrum(ax2,detailEnd,floorDb,'Measured Spectrum (Harmonic Detail)');
if page==2 && detailEnd==22, xticks(ax2,0:2:22); end
visible = h.Folded_Hz<=detailEnd*1e3 & h.Order<=10;
rows = h(visible,:);
[location,sequence] = sort(rows.Folded_Hz/1e3);
orders = rows.Order(sequence);
% Coincident harmonics share a label. Nearby labels can use two heights.
group = cumsum([true;diff(location)>2*m.Bin_Hz/1e3]);
lastX = -Inf;
labelRow = 0;
for j = unique(group(:))'
    use = group==j;
    x = mean(location(use));
    xLabel = min(x+0.004*detailEnd,0.96*detailEnd);
    if xLabel-lastX<0.075*detailEnd, labelRow = 1-labelRow; else, labelRow = 0; end
    alignment = 'left';
    if xLabel>=0.90*detailEnd, alignment = 'right'; end
    text(ax2,xLabel,1-17*labelRow,strjoin("H"+string(sort(orders(use))),"/"), ...
        'FontSize',10,'Color',[0.15 0.15 0.15],'VerticalAlignment','top', ...
        'HorizontalAlignment',alignment,'Clipping','on');
    lastX = xLabel;
end

ax3 = nexttile(tiles);
plot(ax3,fk,dbfs,'Color',blue,'LineWidth',0.55);
formatSpectrum(ax3,nyquist,floorDb,'Measured Spectrum (Full Nyquist Band)');
set([ax1 ax2 ax3],'FontName','Arial','FontSize',11,'TickDir','in','Layer','top');
grid(ax1,'on'); box(ax1,'on');
lab3.savePlot(fig,folder,sprintf('page%d_spectrum',page));
end

function formatSpectrum(ax,stop,floorDb,heading)
xlim(ax,[0 stop]);
ylim(ax,[floorDb 6]); yticks(ax,-125:25:0);
xlabel(ax,'Frequency (kHz)'); ylabel(ax,'Bin power (dBFS)');
title(ax,heading); grid(ax,'on'); box(ax,'on');
end
