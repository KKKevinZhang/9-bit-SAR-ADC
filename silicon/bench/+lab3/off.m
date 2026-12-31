function off(v)
for ch=1:2
    try
        writeline(v,sprintf('OUTP%d OFF',ch));
        assert(str2double(writeread(v,sprintf('OUTP%d?',ch)))==0);
    catch
        warning('Check CH%d output at the generator and turn it off manually.',ch);
    end
end
end
