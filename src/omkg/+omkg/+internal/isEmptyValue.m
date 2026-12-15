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
%   tf (1,1) logical - True if the value is empty, missing, or text with
%       no characters.
%
%   An unset openMINDS text property holds an empty string array, and
%   jsondecode gives null as []; isempty covers both. Text with no
%   characters ("", or '' as jsondecode gives it) also counts as empty.
%   openMINDS keeps "" as a value and checks it against the property's
%   pattern, so a "" from the KG for a property with a pattern would fail
%   the conversion of the whole instance. The KG holds "" for optional
%   text such as DatasetVersion.fullName, where it carries no information.

    if isempty(value)
        tf = true;
    elseif isstring(value)
        tf = all(ismissing(value) | value == "");
    else
        tf = false;
    end
end
