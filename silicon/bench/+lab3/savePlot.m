function savePlot(fig,folder,name)
% Native MATLAB figure plus a fixed 16:9, 300 dpi PNG.
set(fig,'Units','pixels','Position',[100 100 1280 720], ...
    'PaperUnits','inches','PaperSize',[12.8 7.2], ...
    'PaperPositionMode','manual','PaperPosition',[0 0 12.8 7.2], ...
    'Color','w','InvertHardcopy','off');
drawnow;
savefig(fig,fullfile(folder,[name '.fig']));
print(fig,fullfile(folder,[name '.png']),'-dpng','-r300');
end
