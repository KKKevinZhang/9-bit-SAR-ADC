function captureDslogic(c,seconds,file,log)
% Empty destination checks hardware and settings before enabling the generator.
mode = "capture";
if strlength(file)==0, mode = "check"; end
root = fileparts(fileparts(mfilename('fullpath')));
script = fullfile(root,'capture_dslogic.py');
assert(isfile(c.dslogicPython),'Python not found: %s. See README.md.',c.dslogicPython);
assert(isfile(script),'Missing DSLogic helper: %s.',script);
assert(usejava('jvm'),'DSLogic acquisition requires MATLAB with the JVM. Use MATLAB Desktop.');
validateattributes(c.dslogicRateHz,{'numeric'},{'scalar','integer','positive'});
validateattributes(c.dslogicThresholdV,{'numeric'},{'scalar','finite','>=',0,'<=',5});
validateattributes(c.dslogicTimeoutSec,{'numeric'},{'scalar','finite','positive'});
validateattributes(seconds,{'numeric'},{'scalar','finite','positive'});
if isfinite(c.logicRateHz)
    assert(abs(c.logicRateHz/c.dslogicRateHz-1)<0.001, ...
        'c.logicRateHz disagrees with the requested DSLogic sample rate.');
end
args = [string(c.dslogicPython), "-u", string(script), ...
    "--rate", compose("%.0f",c.dslogicRateHz), ...
    "--threshold", compose("%.9g",c.dslogicThresholdV), ...
    "--seconds", compose("%.12g",seconds), ...
    "--timeout", compose("%.9g",c.dslogicTimeoutSec)];
if ~isempty(c.dslogicDeviceIndex)
    validateattributes(c.dslogicDeviceIndex,{'numeric'},{'scalar','integer','nonnegative'});
    args = [args, "--device-index", compose("%.0f",c.dslogicDeviceIndex)];
end
if mode=="check"
    args = [args, "--check"];
else
    args = [args, "--output", string(file)];
    assert(~isfile(file),'Choose a new capture destination: %s.',file);
end
% Pass paths as separate process arguments.
argv = java.util.ArrayList();
for arg = args
    argv.add(java.lang.String(char(arg)));
end
builder = javaObject('java.lang.ProcessBuilder',argv);
builder.redirectErrorStream(true);
builder.redirectOutput(java.io.File(char(log)));
process = builder.start();
guard = onCleanup(@() stopChild(process));
started = tic;
deadline = c.dslogicTimeoutSec + 90 + seconds;
while process.isAlive()
    assert(toc(started)<deadline,'DSLogic %s timed out. See %s.',mode,log);
    pause(0.1);
end
status = process.exitValue();
clear guard
report = "";
if isfile(log), report = string(fileread(log)); end
assert(status==0,'DSLogic %s failed (exit %d). See %s.\n%s',mode,status,log,report);
if mode=="capture"
    assert(isfile(file),'DSLogic exited without creating %s. See %s.',file,log);
end
fprintf('%s',report);
end

function stopChild(process)
if process.isAlive(), process.destroyForcibly(); end
end
