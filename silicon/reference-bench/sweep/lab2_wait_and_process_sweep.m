function lab2_wait_and_process_sweep(runDir)
started=tic; lastCount=-1;
while true
    try
        state=jsondecode(fileread(fullfile(runDir,'run_status.json')));
    catch
        pause(2); continue;
    end
    if state.completed~=lastCount
        fprintf('Waiting for sweep: %d/%d records\n',state.completed,state.total);
        lastCount=state.completed;
    end
    if string(state.state)=="complete", break; end
    if string(state.state)=="failed", error('Sweep stopped: %s',state.message); end
    assert(toc(started)<600,'Timed out waiting for the sweep to complete.');
    pause(5);
end
lab2_process_automated_sweep(runDir);
end
