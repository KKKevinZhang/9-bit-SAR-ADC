function rails = readRails(mapping,readCount)
% Read observed voltages and currents. The supply output settings are untouched.
if nargin<2, readCount = 3; end
validateattributes(readCount,{'numeric'},{'scalar','integer','positive'});
rails = mapping;
n = height(rails);
V = zeros(n,1);
I = V;
P = V;
for j = 1:n
    if strlength(rails.VISA(j))==0
        readings = [str2double(input(sprintf('%s measured voltage (V): ',rails.Name(j)),'s')), ...
                    str2double(input(sprintf('%s measured delivered current (A, e.g. 0.0012): ',rails.Name(j)),'s'))];
    else
        v = visadev(rails.VISA(j));
        configureTerminator(v,"LF");
        v.Timeout = 8;
        id = upper(writeread(v,"*IDN?"));
        ch = rails.Channel(j);
        assert(contains(id,"E36313A") || contains(id,"E36441A"),'Unsupported PSU: %s',id);
        validateattributes(ch,{'numeric'},{'scalar','integer','positive','<=',3+double(contains(id,"E36441A"))});
        if contains(id,"E36313A")
            arg = sprintf(' CH%d',ch);
        else
            arg = sprintf(' (@%d)',ch);
        end
        readings = zeros(readCount,2);
        for k = 1:readCount
            readings(k,1) = str2double(writeread(v,"MEAS:VOLT?"+arg));
            readings(k,2) = str2double(writeread(v,"MEAS:CURR?"+arg));
        end
        clear v
    end
    assert(all(isfinite(readings),'all') && all(readings(:,1)>0 & readings(:,1)<1e6) && ...
        all(readings(:,2)>=0 & readings(:,2)<1e6), ...
        '%s: invalid voltage/current. Check output, channel and low-current measurement range.',rails.Name(j));
    V(j) = mean(readings(:,1));
    I(j) = mean(readings(:,2));
    P(j) = mean(prod(readings,2));
end
rails.Voltage_V = V;
rails.Current_A = I;
rails.Power_W = P;
fprintf('Measured power = %.6g mW\n',1e3*sum(P));
end
