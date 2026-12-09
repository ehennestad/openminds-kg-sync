function mustBeValidUUID(identifier)
% mustBeValidUUID - Validate identifier as a UUID.
%
% Throws an error if the identifier is not a UUID in the RFC 4122 format.
%
% See also omkg.util.isValidUUID

    if ~omkg.util.isValidUUID(identifier)
        error("OMKG:validator:InvalidUUID", ...
              "Identifier must be a valid UUID. Got: %s", identifier);
    end
end
