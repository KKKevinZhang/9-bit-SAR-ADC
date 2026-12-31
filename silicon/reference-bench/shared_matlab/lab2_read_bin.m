function [codes,volts] = lab2_read_bin(path,c,expectedN)
if nargin<2, c=lab2_config(); end
if nargin<3, expectedN=[]; end
d=dir(path);
assert(isscalar(d) && ~d.isdir,'lab2:File','File missing or ambiguous: %s',path);
assert(d.bytes>0 && mod(d.bytes,8)==0,'lab2:Format','Expected positive file size divisible by 8.');
if ~isempty(expectedN)
    assert(d.bytes==8*expectedN,'lab2:Length','Expected %d bytes; found %d.',8*expectedN,d.bytes);
end
fid=fopen(path,'rb','ieee-le');
assert(fid>=0,'lab2:Open','Cannot open %s',path);
clean=onCleanup(@() fclose(fid));
% Each sample is one code followed by three zero words.
raw=fread(fid,[4,Inf],'uint16=>double');
assert(size(raw,1)==4 && all(raw(2:4,:)==0,'all'),'lab2:Padding',...
    'Padding differs from the Lab configuration. Inspect the actual export format.');
codes=raw(1,:).';
assert(all(codes<2^c.bits),'lab2:Codes','ADC codes exceed configured bit depth.');
volts=codes*(c.vref/2^c.bits);
end
