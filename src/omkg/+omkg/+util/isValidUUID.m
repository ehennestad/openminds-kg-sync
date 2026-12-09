function tf = isValidUUID(identifier)
% isValidUUID - Whether text is a UUID in the RFC 4122 format
%
% Syntax:
%   tf = omkg.util.isValidUUID(identifier)
%
% Input Arguments:
%   identifier - Text to test, of any size.
%
% Output Arguments:
%   tf - True for each element that is 32 hexadecimal digits grouped
%        8-4-4-4-12 and separated by hyphens, with nothing around them.
%        Either case of hexadecimal digit is accepted.
%
% See also omkg.validator.mustBeValidUUID

    UUID_PATTERN = "^[0-9a-fA-F]{8}-" + ...
                   "[0-9a-fA-F]{4}-" + ...
                   "[0-9a-fA-F]{4}-" + ...
                   "[0-9a-fA-F]{4}-" + ...
                   "[0-9a-fA-F]{12}$";

    tf = matches(identifier, regexpPattern(UUID_PATTERN));
end
