classdef KGMetadataStore < openminds.interface.MetadataStore
% KGMetadataStore - Metadata store implementation for EBRAINS Knowledge Graph
%
% This class handles saving openMINDS instances to the EBRAINS KG with
% intelligent handling of linked vs embedded properties:
%
% LINKED PROPERTIES:
%   - Saved as separate instances in KG
%   - Referenced by ID only in parent instance
%
% EMBEDDED PROPERTIES:
%   - Serialized inline within parent instance
%   - Not saved as separate KG instances

    properties (SetAccess = private)
        DefaultServer (1,1) ebrains.kg.enum.KGServer
        DefaultSpace (1,1) string
    end

    properties
        % How an instance that already has a KG identifier is written. The
        % mode lives on the store rather than on save() because
        % openminds.Node.save forwards nothing but IsEmbedded, and linked
        % instances are reached through that method. A store-level mode
        % therefore applies to every instance a single save reaches.
        SaveMode (1,1) omkg.enum.SaveMode = omkg.enum.SaveMode.Update
    end

    properties (Access = private)
        InstanceClient = ebrains.kg.api.InstancesClient()
        SpaceConfiguration omkg.util.SpaceConfiguration
        Verbose (1,1) logical = true
        PayloadLogFolder (1,1) string = missing % todo: Expose in constructor?
    end

    methods
        function obj = KGMetadataStore(propValues)

            arguments
                propValues.Serializer = omkg.internal.KGSerializer()
                propValues.InstanceClient = ebrains.kg.api.InstancesClient()
                propValues.DefaultServer (1,1) ebrains.kg.enum.KGServer
                propValues.DefaultSpace (1,1) string
                propValues.SpaceConfiguration = omkg.util.SpaceConfiguration.loadDefault()
                propValues.Verbose (1,1) logical = true
                propValues.SaveMode (1,1) omkg.enum.SaveMode = omkg.enum.SaveMode.Update
            end
            obj.set(propValues)
        end
    end

    methods
        function id = save(obj, instance, options)
            arguments
                obj (1,1) omkg.internal.KGMetadataStore
                instance (1,1) openminds.Node
                options.IsEmbedded (1,1) logical = false
            end

            if instance.isReference()
                id = instance.id;
                return
            end

            linkedTypes = instance.getLinkedInstances();
            embeddedTypes = instance.getEmbeddedInstances();

            % Recursively save linked types
            for i = 1:numel(linkedTypes)
                currentValue = linkedTypes{i};
                if openminds.utility.isControlledInstance(currentValue) ...
                        && omkg.internal.conversion.isOpenMindsInstanceIRI(string(currentValue.id))
                    % A library term already exists in the KG's
                    % "controlled" space and is not saved again. The link
                    % to it goes out with the term's openMINDS IRI as @id,
                    % and that is enough: the KG resolves a link's @id
                    % against every schema:identifier alias of its
                    % instances, and each controlled instance lists its
                    % openMINDS IRI there. Verified on preprod, 2026-09-12:
                    % a Subject created with species @id
                    % .../instances/species/musMusculus was stored linking
                    % to the KG UUID of that instance.
                    %
                    % The class check alone is not enough: TermSuggestion
                    % is a controlled-term type but has no library
                    % instance, so one carrying a blank-node id must be
                    % saved like any other linked node, or the parent's
                    % payload goes out with an @id the KG rejects.
                    continue
                end
                currentValue.save(obj);
            end

            % Recursively save embedded types
            for i = 1:numel(embeddedTypes)
                currentValue = embeddedTypes{i};
                currentValue.save(obj, 'IsEmbedded', true);
            end

            if options.IsEmbedded
                id = instance.id;
                % Embedded instances are not saved on their own.
            else
                instanceID = instance.id;

                % Save instance
                jsonDoc = instance.serialize("Serializer", obj.Serializer);

                if obj.isKgIdentifier(instanceID)
                    uuid = omkg.util.getIdentifierUUID(instanceID);

                    if ~ismissing(obj.PayloadLogFolder)
                        filename = "kg_payload_" + uuid + ".jsonld";
                        savePath = fullfile(obj.PayloadLogFolder, filename);
                        fid = fopen(savePath, "wt");
                        fileCleanup = onCleanup(@() fclose(fid));
                        fwrite(fid, jsonDoc)
                    end

                    if obj.SaveMode == omkg.enum.SaveMode.Update
                        obj.InstanceClient.updateInstance(uuid, jsonDoc, "returnPayload", false, "Server", obj.DefaultServer);
                        if obj.Verbose
                            fprintf('Updated instance "%s" of type "%s".\n', string(instance), class(instance))
                        end

                    elseif obj.SaveMode == omkg.enum.SaveMode.Replace
                        obj.InstanceClient.replaceInstance(uuid, jsonDoc, "returnPayload", false, "Server", obj.DefaultServer);
                        if obj.Verbose
                            fprintf('Replaced instance "%s" of type "%s".\n', string(instance), class(instance))
                        end
                    else
                        error("OMKG:KGMetadataStore:UnsupportedSaveMode", ...
                            "Unsupported save mode: %s", obj.SaveMode.Name)
                    end
                    id = instanceID; % Return the existing ID

                else % Create new instance

                    uuid = obj.getUuidFromInstance(instance);

                    % Determine space to save to
                    if obj.DefaultSpace == "auto"
                        space = obj.resolveSpace(instance);
                    else
                        space = obj.DefaultSpace;
                    end

                    resp = obj.InstanceClient.createNewInstanceWithId(uuid, jsonDoc, ...
                        "space", space, ...
                        "returnPayload", true, ...
                        "Server", obj.DefaultServer);
                    resp = omkg.internal.conversion.normalizeJsonLdKeywords(resp);
                    id = resp.data.at_id;

                    if obj.Verbose
                        fprintf('Saved instance "%s" of type "%s" to space "%s" with id "%s".\n', string(instance), class(instance), space, id)
                    end

                    % Todo: consider if this should be done here. MetadataStore
                    % must have access to set id of instance
                    % Update the local instance with the new KG ID
                    % instance.id = id;
                end
            end
        end

        function instances = load(~, ~) %#ok<STOUT>
            error('load is not implemented for KG Metadata Stores.')
            % Todo: load space?
        end
    end

    methods (Access = private)
        function isKg = isKgIdentifier(~, identifier)
            % Check if identifier is a KG identifier (contains KG URL pattern)
            if isempty(identifier) || ~ischar(identifier) && ~isstring(identifier)
                isKg = false;
            else
                kgPrefix = omkg.constants.KgInstanceIRIPrefix;
                isKg = startsWith(string(identifier), kgPrefix);
            end
        end

        function tf = isBlankNodeIdentifier(~, identifier)
            tf = startsWith(identifier, '_:');
        end

        function uuid = getUuidFromInstance(obj, instance)
        % getUuidFromInstance - The UUID to create a KG instance under
        %
        %   A blank node labelled with a UUID, which is what openMINDS
        %   generates, is created under that UUID. The label travels with
        %   the instance through a serialized document, so the same local
        %   instance always reaches the same KG instance.
        %
        %   Any other blank-node label, such as "_:john", names the node
        %   only within the document it came from and cannot be a KG id,
        %   so a UUID is generated for it. The generated UUID reaches the
        %   instance that was saved, through the id the create returns,
        %   but not the document it was built from: rebuilding the
        %   instance from that document and saving it creates a second KG
        %   instance.

            identifier = string(instance.id);

            if ~isscalar(identifier) || ismissing(identifier) || identifier == ""
                error('OMKG:KGMetadataStore:UnsupportedIdentifier', ...
                    ['Cannot create a KG instance from "%s" of type "%s": ', ...
                    'it carries no identifier. Give it a blank node ', ...
                    'identifier ("_:<label>"), or its KG identifier if the ', ...
                    'Knowledge Graph already holds it.'], ...
                    string(instance), class(instance))
            end

            if ~obj.isBlankNodeIdentifier(identifier)
                error('OMKG:KGMetadataStore:UnsupportedIdentifier', ...
                    ['Cannot create a KG instance from "%s" of type "%s": ', ...
                    'its identifier "%s" is neither a KG identifier nor a ', ...
                    'blank node identifier ("_:<label>").'], ...
                    string(instance), class(instance), identifier)
            end

            label = extractAfter(identifier, "_:");
            if omkg.util.isValidUUID(label)
                uuid = label;
            else
                uuid = string(matlab.lang.internal.uuid());
            end
        end

        function space = resolveSpace(obj, instance)
            type = openminds.enum.Types.fromClassName(class(instance));
            space = obj.SpaceConfiguration.getSpace(type);
        end
    end
end
