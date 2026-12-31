function c = lab2_config()
c.root = fileparts(mfilename('fullpath'));
c.fs = 1e6; c.N = 262144; c.vref = 5; c.bits = 16;
c.harmonics = 2:5;
c.windowBeta = 18;
c.mainLobeHalfBins = 8;
c.dcGuardBins = 8;
c.bandHz = [0,c.fs/2];
c.frequencyToleranceHz = 2*c.fs/c.N;
c.frequencyToleranceRelative = 1e-4;
c.linearityMinExpectedHits = 20;
c.linearityTrimCodes = 10;
end
