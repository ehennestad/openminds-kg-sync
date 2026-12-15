function tf = isEmptyValue(value)
% isEmptyValue - Determine whether a property value should count as empty
%
% Syntax:
%   tf = omkg.internal.isEmptyValue(value)
%
% Input Arguments:
%   value - The candidate property value: a value decoded from a KG
%       payload, or a field of an instance's toStruct().
%
% Output Arguments:
%   tf (1,1) logical - True if the value is absent: null, an empty array,
%       or a missing string. Text is a value, also when it is empty.
%
%   openMINDS keeps empty text distinct from an unset text property: an
%   unset property holds an empty string array, and "" is a value that is
%   kept and written. jsondecode gives "" as '' (a 0-by-0 char), which
%   isempty reports as empty, so char is tested before isempty. The rule is
%   the one openMINDS applies in ControlledTerm.isEmptyValue, which is
%   private there.

    if ischar(value)
        tf = false;
    elseif isstring(value)
        tf = all(ismissing(value));
    else
        tf = isempty(value);
    end
end
