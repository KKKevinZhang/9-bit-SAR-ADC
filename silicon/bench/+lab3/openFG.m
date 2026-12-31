function [v,identity] = openFG(address)
% Identify the function generator.
if strlength(address)==0
    devices = visadevlist;
    vendor = upper(string(devices.Vendor));
    model = upper(string(devices.Model));
    rows = ((contains(vendor,"KEYSIGHT") | contains(vendor,"AGILENT")) & contains(model,"33532A")) ...
        | (contains(vendor,"TEKTRONIX") & ismember(model,["AFG3022C","AFG3052C"]));
    if nnz(rows)~=1
        disp(devices);
        error('Set c.generator to the ResourceName of the 33532A, AFG3022C or AFG3052C shown by visadevlist.');
    end
    address=string(devices.ResourceName(rows));
end
v=visadev(address);
v.Timeout=8;
configureTerminator(v,"LF");
identity=strip(writeread(v,"*IDN?"));
parts=strip(split(upper(identity),","));
assert(numel(parts)>=2,'Invalid generator identity: %s',identity);
keysight = any(contains(parts(1),["KEYSIGHT","AGILENT"])) && contains(parts(2),"33532A");
tek = contains(parts(1),"TEKTRONIX") && ismember(parts(2),["AFG3022C","AFG3052C"]);
assert(keysight || tek,'Unexpected generator: %s',identity);
fprintf('Generator: %s\n',identity);
end
