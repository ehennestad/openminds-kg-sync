function [instances, nextPageFcn, numListed] = kglist(type, kgOptions, options)
% kglist - List instances for a specified type
%
% Syntax:
%   instances = kglist(type)
%   [instances, nextPageFcn] = kglist(type, Name, Value)
%   [instances, nextPageFcn, numListed] = kglist(type, Name, Value)
%
% Output Arguments:
%   instances   - Instances of the listed type. An instance the Knowledge
%                 Graph returned but that could not be converted is left
%                 out, and every such instance is reported in one warning
%                 (OMKG:kglist:ConversionFailed) with its identifier and
%                 the reason, so the array may be shorter than the page.
%                 Properties the openMINDS type does not declare are
%                 dropped, and reported in one warning for the page
%                 (OMKG:ConvertKgNode:UnsupportedProperty) with the number
%                 of instances each was dropped from.
%   nextPageFcn - Function handle that lists the next page with the same
%                 options (space, stage, filter, server, client). The
%                 offset advances by the number of instances the Knowledge
%                 Graph returned for this page, so a server that caps the
%                 page size is paged through completely. Calling it past
%                 the end of the listing lists nothing more.
%   numListed   - Number of instances the Knowledge Graph returned for
%                 this page, counting the ones that failed to convert.
%                 Zero means the listing is exhausted. This is what a
%                 paging loop tests: instances being empty does not mean
%                 the end, since a page whose every instance failed to
%                 convert is empty too.
%
% Example:
%   [people, nextPage, numListed] = kglist("Person", "space", "common", "size", 20);
%   while numListed > 0
%       % ... process people ...
%       [people, nextPage, numListed] = nextPage();
%   end

    arguments
        type (1,1) openminds.enum.Types
        % opts.searchByLabel          string - Deactivated - can not confirm how this works.
        kgOptions.filterProperty  string {mustBePropertyOfType(kgOptions.filterProperty, type)}
        kgOptions.filterValue     string
        kgOptions.from            uint64
        kgOptions.size            uint64
        kgOptions.space (1,1) string = omkg.getpref("DefaultSpace")
        kgOptions.stage (1,1) ebrains.kg.enum.KGStage = "RELEASED"
        kgOptions.Server (1,1) ebrains.kg.enum.KGServer = omkg.getpref("DefaultServer")
        options.Client ebrains.kg.api.InstancesClient = ebrains.kg.api.InstancesClient()
    end

    omkg.internal.checkEnvironment()

    % Snapshot the request before filterProperty is expanded to its IRI,
    % since the next page is requested through kglist again and its
    % validator expects the plain property name.
    pageRequest = kgOptions;
    if ~isfield(pageRequest, "from")
        pageRequest.from = uint64(0);
    end

    if isfield(kgOptions, "filterProperty")
        mustHaveFilterValue(kgOptions)
        kgOptions.filterProperty = expandPropertyName(kgOptions.filterProperty);
    end

    if kgOptions.space == "auto" % Autoresolve space for given type
        kgOptions.space = omkg.util.resolveSpace(type);
    end

    % Initialize outputs
    instances = feval(sprintf('%s.empty', type.ClassName));
    nextPageFcn = @() exhaustedPage(type);
    numListed = 0;

    % Get instances from KG API Client
    nvPairs = namedargs2cell(kgOptions);
    data = options.Client.listInstances(type, nvPairs{:});

    if isempty(data); return; end

    % Post-process (convert to openMINDS type instances)
    data = omkg.internal.conversion.normalizeJsonLdKeywords(data);
    if ~iscell(data)
        data = num2cell(data);
    end

    numListed = numel(data);
    converted = cell(1, numListed);
    failed = struct('Identifier', cell(1, numListed), 'Reason', cell(1, numListed));
    numFailed = 0;

    droppedProperties = omkg.internal.conversion.DroppedPropertyLog();
    for i = 1:numListed
        try
            % Counted only for the instances that convert and are returned
            nodeDroppedProperties = omkg.internal.conversion.DroppedPropertyLog();
            converted{i} = omkg.internal.conversion.convertKgNode(data{i}, ...
                DroppedProperties=nodeDroppedProperties);
            droppedProperties.append(nodeDroppedProperties)
        catch ME
            numFailed = numFailed + 1;
            failed(numFailed).Identifier = string(data{i}.at_id);
            failed(numFailed).Reason = deepestCause(ME);
        end
    end
    failed = failed(1:numFailed);

    % Only the instances that converted are returned. A placeholder for
    % a failed one would be a node with a blank identifier and no
    % content, which a collection could not tell from a real node.
    converted = converted(~cellfun(@isempty, converted));
    if ~isempty(converted)
        instances = [converted{:}];
    end
    droppedProperties.report()
    reportFailedConversions(failed, numListed)

    pageRequest.from = pageRequest.from + numListed;
    pageArgs = namedargs2cell(pageRequest);
    clientArgs = namedargs2cell(options);
    nextPageFcn = @() kglist(type, pageArgs{:}, clientArgs{:});
end

function [instances, nextPageFcn, numListed] = exhaustedPage(type)
% The page after the last one: nothing more to list, and a pager that can
% be called again without the caller having to guard it.
    instances = feval(sprintf('%s.empty', type.ClassName));
    nextPageFcn = @() exhaustedPage(type);
    numListed = 0;
end

function reportFailedConversions(failed, numListed)
% One warning for the whole page, naming each instance that was left out
% and why, so a shorter page is never silent. Only the first few are
% named, so a large page cannot bury the rest of the session's output.
    maxNamed = 10;
    if isempty(failed)
        return
    end
    named = failed(1:min(numel(failed), maxNamed));
    details = arrayfun(@(entry) sprintf('  %s: %s', entry.Identifier, entry.Reason), ...
        named, 'UniformOutput', false);
    if numel(failed) > maxNamed
        details{end+1} = sprintf('  ...and %d more', numel(failed)-maxNamed);
    end
    warning('OMKG:kglist:ConversionFailed', ...
        ['%d of the %d instances the Knowledge Graph returned could not be ', ...
        'converted and were left out:\n%s'], numel(failed), numListed, strjoin(details, newline))
end

function reason = deepestCause(ME)
% The innermost cause names what was wrong with the data; the outer
% messages only say which instance it was.
    while ~isempty(ME.cause)
        ME = ME.cause{1};
    end
    reason = string(strtok(ME.message, newline));
end

function mustBePropertyOfType(propertyName, type)
    arguments
        propertyName (1,1) string
        type (1,1) openminds.enum.Types
    end

    instanceProps = string( properties( feval(type.ClassName) ) );
    if ~ismember(propertyName, instanceProps)
        instancePropsStr = strjoin("  - " + instanceProps, newline);
        error(...
            "OMKG:kglist:validator:InvalidPropertyName", ...
            ['filterProperty "%s" is not a property of type "%s". ' ...
            'Please provide one of the following property names ' ...
            'instead:\n%s\n'], propertyName, string(type), instancePropsStr)
    end
end

function mustHaveFilterValue(kgOptions)
    assert(isfield(kgOptions, "filterValue"), ...
        "OMKG:kglist:validator:FilterValueMissing", ...
        ['Please provide a corresponding filterValue for ', ...
        'filterProperty "%s"'], kgOptions.filterProperty)
end

function expandedName = expandPropertyName(name)
    expandedName = sprintf("%s%s", openminds.constant.PropertyIRIPrefix, name);
end
