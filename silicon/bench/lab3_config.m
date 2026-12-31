function c = lab3_config(page)
% Default settings from the reported measurement runs.
if nargin == 0, page = 4; end
assert(ismember(page,[2 3 4 5 6]),'Select a report page from 2 to 6.');
c.generator = "";
c.sineVpp = 2.8;
c.sineOffsetV = 0.515;
c.clockHz = 2e6;
c.clockVpp = 2.5;
c.clockOffsetV = 1.25;
c.clockDutyPct = 30;
c.settleSeconds = 1;
c.maxBoardClockHz = 10e6;

c.bitsLSBfirst = "D" + string(0:8);
c.eoc = "D9";
c.clock = "D10";
c.edge = "falling";
c.delayNs = -224;
c.minEocHighTicks = 3;
c.encoding = "offset_binary";
c.logicRateHz = NaN;
c.expectedFs = NaN;
c.clockPerConversion = 1;
if ismember(page,[2 3])
    c.sineVpp = 3;
    c.sineOffsetV = 0.495;
    c.delayNs = -40;
end

c.captureMode = "dslogic";
c.dslogicPython = fullfile(fileparts(mfilename('fullpath')),'.venv-dslogic','Scripts','python.exe');
c.dslogicRateHz = 250e6;
c.dslogicThresholdV = 1.2;
c.dslogicDeviceIndex = [];
c.dslogicTimeoutSec = 60;
c.dslogicMinSeconds = 0.2;
c.dslogicLinearitySeconds = 0.2;
c.maxHarmonic = 10;
c.sweepHz = logspace(3,5,21);
c.histToneHz = 997.3;
c.histMinCodes = 65536;
c.allowPartialLinearity = page == 6;

% Page 5: scope CH1 = monitor output, CH2 = DUT rail voltage.
c.powerFs = logspace(3,7,21);
c.powerToneHz = 137;
c.monitorScope = "auto";
c.monitorSenseCh = 1;
c.monitorRailCh = 2;
c.monitorZeroV = 0;
c.monitorSensitivityVperA = 10000;
c.monitorReferenceCh = [];
c.monitorDutRailV = 1;
c.monitorReadCount = 5;
c.monitorVerifyDigital = false;
c.monitorOtherRails = table;
c.powerReadCount = 3;
c.outputRoot = fullfile(fileparts(mfilename('fullpath')),'results');
c.resumeFolder = "";
end
