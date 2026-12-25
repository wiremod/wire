/******************************************************************************\
  Unit conversion
\******************************************************************************/

__e2setcost(2) -- approximated

e2function number toUnit(string rv1, rv2)
    return WireLib.ToUnit(rv1, rv2) or -1
end

e2function number fromUnit(string rv1, rv2)
    return WireLib.FromUnit(rv1, rv2) or -1
end

e2function number convertUnit(string rv1, string rv2, rv3)
    local factor = WireLib.ConvertUnit(rv1, rv2)
    if factor then return rv3 * factor end
    return -1
end
