function kgNode = mapLegacyPropertyNames(kgNode, typeName)
% mapLegacyPropertyNames - Move properties stored under pre-v4 names to their current names
%
% Syntax:
%   kgNode = omkg.internal.conversion.mapLegacyPropertyNames(kgNode, typeName)
%
% Input Arguments:
%   kgNode   (1,1) struct - A Knowledge Graph node with the namespace IRI
%                           already removed from its property names.
%   typeName (1,1) string - Short name of the node's openMINDS class, e.g.
%                           "Contribution". The table is keyed by the same
%                           name.
%
% Output Arguments:
%   kgNode - The node with each legacy property renamed to its current
%            name, when the current name held no value.
%
% The Knowledge Graph stores some properties under names from before
% openMINDS v4. The table in resources/defaults/legacy_property_names.json
% says, per type, which current property a legacy value belongs to. The
% legacy value is moved to the current name when the node lacks the
% current name or holds an empty value under it; an empty value is how the
% Knowledge Graph writes an unset property. When the current name holds a
% value, that value is kept and the legacy copy is dropped. Nodes of
% FileRepository, LivePaperSection and HardwareSystem were observed to
% hold the same value under both names.

    arguments
        kgNode (1,1) struct
        typeName (1,1) string
    end

    nameTable = legacyNameTable();
    if ~isfield(nameTable, typeName)
        return
    end

    aliases = nameTable.(typeName);
    for legacyName = string(fieldnames(aliases))'
        if ~isfield(kgNode, legacyName)
            continue
        end
        currentName = string(aliases.(legacyName));
        currentHoldsValue = isfield(kgNode, currentName) ...
            && ~omkg.internal.isEmptyValue(kgNode.(currentName));
        if ~currentHoldsValue
            kgNode.(currentName) = kgNode.(legacyName);
        end
        kgNode = rmfield(kgNode, legacyName);
    end
end

function nameTable = legacyNameTable()
% The table is read once per session; the file does not change at run time.
    persistent cached
    if isempty(cached)
        filePath = fullfile(omkg.toolboxdir(), 'omkg', 'resources', 'defaults', ...
            'legacy_property_names.json');
        cached = jsondecode(fileread(filePath));
        % jsondecode renames the leading-underscore comment key to x_comment.
        if isfield(cached, 'x_comment')
            cached = rmfield(cached, 'x_comment');
        end
    end
    nameTable = cached;
end
