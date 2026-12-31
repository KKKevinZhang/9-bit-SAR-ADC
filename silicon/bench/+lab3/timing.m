function c=timing(c)
if isnan(c.delayNs)
    c.delayNs=str2double(input('Stable bus sampling delay from selected EOC edge in ns (signed): ','s'));
end
validateattributes(c.delayNs,{'numeric'},{'scalar','finite'});
end
