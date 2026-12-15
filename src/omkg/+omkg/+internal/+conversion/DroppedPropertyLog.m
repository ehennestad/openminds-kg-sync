classdef (Sealed) DroppedPropertyLog < handle
% DroppedPropertyLog - Collect the properties dropped while a response is converted
%
%   convertKgNode drops a property that the openMINDS type does not
%   declare. A KG property stored for every instance of a type would give
%   one warning per instance, so a caller that converts many instances,
%   such as kglist, passes one log to convertKgNode for all of them and
%   calls report once at the end. report issues a single warning,
%   OMKG:ConvertKgNode:UnsupportedProperty, listing each type and property
%   name with the number of instances it was dropped from.
%
% Example:
%   droppedProperties = omkg.internal.conversion.DroppedPropertyLog();
%   omNodes = omkg.internal.conversion.convertKgNode(kgNodes, ...
%       DroppedProperties=droppedProperties);
%   droppedProperties.report()

    properties (SetAccess = private)
        % TypeNames - openMINDS class name of each dropped property
        TypeNames (1,:) string = string.empty(1, 0)

        % PropertyNames - Name of each dropped property, as the KG has it
        PropertyNames (1,:) string = string.empty(1, 0)

        % Counts - Number of instances each property was dropped from
        Counts (1,:) double = zeros(1, 0)
    end

    methods
        function record(obj, typeName, propertyName)
        % record - Count one instance of typeName that dropped propertyName
            arguments
                obj (1,1) omkg.internal.conversion.DroppedPropertyLog
                typeName (1,1) string
                propertyName (1,1) string
            end

            isEntry = obj.TypeNames == typeName & obj.PropertyNames == propertyName;
            if any(isEntry)
                obj.Counts(isEntry) = obj.Counts(isEntry) + 1;
            else
                obj.TypeNames(end+1) = typeName;
                obj.PropertyNames(end+1) = propertyName;
                obj.Counts(end+1) = 1;
            end
        end

        function append(obj, other)
        % append - Add the counts of another log to this one
        %
        %   A caller that leaves out an instance which failed to convert
        %   records that instance in a log of its own, and appends it only
        %   when the conversion succeeds.
            arguments
                obj (1,1) omkg.internal.conversion.DroppedPropertyLog
                other (1,1) omkg.internal.conversion.DroppedPropertyLog
            end

            for i = 1:numel(other.Counts)
                for j = 1:other.Counts(i)
                    obj.record(other.TypeNames(i), other.PropertyNames(i))
                end
            end
        end

        function report(obj)
        % report - Issue one warning listing every dropped property, if any
            if isempty(obj.Counts)
                return
            end
            details = compose("  %s.%s (%d instances)", ...
                obj.TypeNames', obj.PropertyNames', obj.Counts');
            details = replace(details, "(1 instances)", "(1 instance)");
            warning("OMKG:ConvertKgNode:UnsupportedProperty", ...
                "Downloaded instances include properties that the current version " + ...
                "of openMINDS does not define. These properties were dropped:\n%s", ...
                strjoin(details, newline))
        end
    end
end
