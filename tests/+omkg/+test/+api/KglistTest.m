classdef KglistTest < matlab.unittest.TestCase
% KglistTest - Unit tests for the kglist function
%
% This test class covers:
% - Basic functionality with different types
% - Filter property validation and usage
% - Pagination functionality
% - Error handling for invalid inputs
% - Edge cases (empty responses, single instances)

    properties (TestParameter)
        % Test with different openMINDS types (assuming these exist)
        validTypes = {openminds.enum.Types.Person, openminds.enum.Types.Dataset}
        paginationSizes = {uint64(5), uint64(10), uint64(50)}
    end

    properties
        MockClient
        OriginalCheckEnvironment
    end

    methods (TestClassSetup)
        function setupEnvironment(testCase)
            testCase.applyFixture(omkg.test.fixtures.KgOpenMindsVersionFixture());
        end
    end

    methods (TestMethodSetup)
        function setupTest(testCase)
            % Create a mock client for testing
            testCase.MockClient = testCase.createMockClient();
        end
    end

    methods (Test)

        function testBasicListInstances(testCase)
            % Test basic instance listing functionality
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockResponse = struct('data', {{}}, 'total', 0);
            % todo: finish this
        end

        function testFailedConversionIsLeftOutAndReported(testCase)
            % An instance the Knowledge Graph returns but that cannot be
            % converted is left out, reported once with its cause, and the
            % next page still starts where this page ended.
            type = openminds.enum.Types.DatasetVersion;
            good = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/dataset-version-good', ...
                'x_type', 'https://openminds.om-i.org/types/DatasetVersion', ...
                'https___openminds_om_i_org_props_shortName', 'good');
            % releaseDate is a date-only property; a timestamp fails its validator
            bad = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/dataset-version-bad', ...
                'x_type', 'https://openminds.om-i.org/types/DatasetVersion', ...
                'https___openminds_om_i_org_props_releaseDate', '2018-02-26T07:00:47+00:00');
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            % A paged response so the page after this one is empty, rather
            % than the same page reported as failed a second time
            mockClient.setPagedListResponse({good, bad}, 'PageSizeCap', 2);

            [instances, pager] = testCase.verifyWarning(...
                @() kglist(type, 'from', uint64(0), 'size', uint64(2), 'Client', mockClient), ...
                'OMKG:kglist:ConversionFailed');

            testCase.assertNumElements(instances, 1);
            testCase.verifyEqual(string(instances(1).id), string(good.x_id));
            testCase.verifyTrue(all(startsWith(string(instances.id), "https://")), ...
                'No placeholder with a blank identifier may be returned');

            testCase.verifyWarningFree(@() pager(), ...
                'The next page holds nothing, so nothing is reported for it');
            testCase.verifyTrue(mockClient.wasCalledWithOptionalParam('listInstances', 'from', uint64(2)), ...
                'The next page starts after both listed instances');
        end

        function testPageWhoseEveryInstanceFailsIsNotTheEndOfTheListing(testCase)
            % Every instance on the page failing leaves the result empty
            % while the Knowledge Graph still had instances to give, so the
            % listed count, not the result, says whether to keep paging.
            type = openminds.enum.Types.DatasetVersion;
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setPagedListResponse(...
                {omkg.test.api.KglistTest.createUnconvertableKgNode('bad-1'), ...
                 omkg.test.api.KglistTest.createUnconvertableKgNode('bad-2')}, 'PageSizeCap', 2);

            [instances, pager, numListed] = testCase.verifyWarning(...
                @() kglist(type, 'size', uint64(2), 'Client', mockClient), ...
                'OMKG:kglist:ConversionFailed');

            testCase.verifyEmpty(instances);
            testCase.verifyClass(instances, type.ClassName, ...
                'An all-failed page must still be an array of the listed type');
            testCase.verifyEqual(numListed, 2, ...
                'The Knowledge Graph listed two instances, so the listing goes on');
            testCase.verifyClass(pager, 'function_handle');
        end

        function testTwoFailuresOnOnePageAreReportedInOneWarning(testCase)
            % One warning per page, naming every instance left out of it.
            type = openminds.enum.Types.DatasetVersion;
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setPagedListResponse(...
                {omkg.test.api.KglistTest.createUnconvertableKgNode('bad-1'), ...
                 omkg.test.api.KglistTest.createUnconvertableKgNode('bad-2')}, 'PageSizeCap', 2);

            testCase.verifyThat(...
                @() kglist(type, 'size', uint64(2), 'Client', mockClient), ...
                matlab.unittest.constraints.IssuesWarnings(...
                    {'OMKG:kglist:ConversionFailed'}, 'RespectingCount', true), ...
                'Both failures belong in one warning for the page');
        end

        function testConversionWarningNamesInstanceAndInnermostCause(testCase)
            % The warning names the instance that was left out and the
            % innermost cause of its failure, which says what was wrong
            % with the data, rather than the outer message, which only
            % says which instance failed.
            type = openminds.enum.Types.DatasetVersion;
            good = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/dataset-version-good', ...
                'x_type', 'https://openminds.om-i.org/types/DatasetVersion', ...
                'https___openminds_om_i_org_props_shortName', 'good');
            bad = omkg.test.api.KglistTest.createUnconvertableKgNode('bad-1');
            [outerLine, innermostLine] = testCase.conversionFailureMessages(bad);
            testCase.assertNotEqual(innermostLine, outerLine, ...
                'The test needs a failure whose innermost cause differs from its outer message');

            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setPagedListResponse({good, bad}, 'PageSizeCap', 2);
            message = testCase.captureConversionWarning(...
                @() kglist(type, 'size', uint64(2), 'Client', mockClient));

            testCase.verifySubstring(message, ...
                "1 of the 2 instances the Knowledge Graph returned could not be converted", ...
                'The warning counts the failures against every instance listed on the page');
            testCase.verifySubstring(message, "  " + string(bad.x_id) + ": " + innermostLine, ...
                'The warning names the failed instance with the innermost cause');
            testCase.verifyThat(message, ~matlab.unittest.constraints.ContainsSubstring(outerLine), ...
                'The outer message only repeats which instance failed');
            testCase.verifyThat(message, ~matlab.unittest.constraints.ContainsSubstring(string(good.x_id)), ...
                'An instance that converted is not named');
        end

        function testConversionWarningNamesAtMostTenInstances(testCase)
            % A page with more than ten failures names the first ten and
            % counts the rest, so one large page cannot flood the output.
            type = openminds.enum.Types.DatasetVersion;
            numFailures = 12;
            maxNamed = 10;
            shortIds = "bad-" + (1:numFailures);
            kgNodes = arrayfun(@(shortId) omkg.test.api.KglistTest.createUnconvertableKgNode(char(shortId)), ...
                shortIds, 'UniformOutput', false);
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setPagedListResponse(kgNodes);

            message = testCase.captureConversionWarning(...
                @() kglist(type, 'size', uint64(numFailures), 'Client', mockClient));

            testCase.verifySubstring(message, ...
                "12 of the 12 instances the Knowledge Graph returned could not be converted");
            % The identifier is followed by ": ", so "bad-1" does not
            % also match "bad-10", "bad-11" or "bad-12"
            for i = 1:maxNamed
                testCase.verifySubstring(message, ...
                    "  https://kg.ebrains.eu/api/instances/" + shortIds(i) + ": ", ...
                    sprintf('Failure %d of %d should be named', i, maxNamed));
            end
            for i = (maxNamed + 1):numFailures
                testCase.verifyThat(message, ~matlab.unittest.constraints.ContainsSubstring(...
                    "https://kg.ebrains.eu/api/instances/" + shortIds(i) + ": "), ...
                    sprintf('Failure %d is past the cap and should not be named', i));
            end
            testCase.verifyTrue(endsWith(message, newline + "  ...and 2 more"), ...
                'The failures past the cap are counted on the last line');
        end

        function testFailedConversionsInStructArrayPage(testCase)
            % jsondecode returns a page whose instances all have the same
            % fields as an N-by-1 struct array rather than a cell array.
            % Each element is converted, and reported, on its own.
            type = openminds.enum.Types.DatasetVersion;
            bad1 = omkg.test.api.KglistTest.createUnconvertableKgNode('bad-1');
            bad2 = omkg.test.api.KglistTest.createUnconvertableKgNode('bad-2');
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setListResponse([bad1; bad2]);

            [message, outputs] = testCase.captureConversionWarning(...
                @() kglist(type, 'Client', mockClient), 3);
            [instances, ~, numListed] = outputs{:};

            testCase.verifyClass(instances, type.ClassName, ...
                'An all-failed page must still be an array of the listed type');
            testCase.verifyEmpty(instances);
            testCase.verifyEqual(numListed, 2, 'Both elements of the struct array were listed');
            testCase.verifySubstring(message, "  " + string(bad1.x_id) + ": ");
            testCase.verifySubstring(message, "  " + string(bad2.x_id) + ": ");
        end

        function testPagerPastTheEndListsNothingMore(testCase)
            % Past the end of the listing the pager returns an empty array
            % of the listed type and a listed count of zero, and the pager
            % it returns can be called again with the same result.
            type = openminds.enum.Types.Person;
            pagedClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            pagedClient.setPagedListResponse(omkg.test.api.KglistTest.createSampleKgData(2));

            [~, pager, numListed] = kglist(type, 'size', uint64(2), 'Client', pagedClient);
            testCase.assertEqual(numListed, 2);

            numCallsPastTheEnd = 3;
            for i = 1:numCallsPastTheEnd
                [instances, pager, numListed] = pager();
                testCase.verifyClass(instances, type.ClassName, ...
                    sprintf('Call %d past the end should return an array of the listed type', i));
                testCase.verifyEmpty(instances, sprintf('Call %d past the end should list nothing', i));
                testCase.verifyEqual(numListed, 0, sprintf('Call %d past the end should count nothing', i));
                testCase.assertClass(pager, 'function_handle', ...
                    sprintf('Call %d past the end should return a pager', i));
            end
        end

        function testDroppedPropertyIsReportedOncePerPage(testCase)
            % A property the v4 type does not declare is dropped from every
            % instance that has it, and reported in one warning for the
            % page with the number of instances, not once per instance.
            type = openminds.enum.Types.DatasetVersion;
            kgNodes = arrayfun(@(i) struct(...
                'x_id', sprintf('https://kg.ebrains.eu/api/instances/dataset-version-%d', i), ...
                'x_type', 'https://openminds.om-i.org/types/DatasetVersion', ...
                'https___openminds_om_i_org_props_shortName', sprintf('dsv %d', i), ...
                'https___openminds_om_i_org_props_type', ...
                    struct('x_id', 'https://kg.ebrains.eu/api/instances/x')), ...
                1:3, 'UniformOutput', false);
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setPagedListResponse(kgNodes, 'PageSizeCap', 3);
            listFcn = @() kglist(type, 'size', uint64(3), 'Client', mockClient);

            testCase.verifyThat(listFcn, ...
                matlab.unittest.constraints.IssuesWarnings(...
                    {'OMKG:ConvertKgNode:UnsupportedProperty'}, 'RespectingCount', true), ...
                'The dropped property belongs in one warning for the page');

            mockClient.setPagedListResponse(kgNodes, 'PageSizeCap', 3);
            message = testCase.captureConversionWarning(listFcn, 1, ...
                "OMKG:ConvertKgNode:UnsupportedProperty");
            testCase.verifySubstring(message, "DatasetVersion.type (3 instances)")
        end

        function testPageThatFullyConvertsIsNotReported(testCase)
            % Nothing is reported when nothing was left out.
            type = openminds.enum.Types.Person;
            pagedClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            pagedClient.setPagedListResponse(...
                omkg.test.api.KglistTest.createSampleKgData(2), 'PageSizeCap', 2);

            [instances, ~, numListed] = testCase.verifyWarningFree(...
                @() kglist(type, 'size', uint64(2), 'Client', pagedClient));

            testCase.verifyNumElements(instances, 2);
            testCase.verifyEqual(numListed, 2);
        end

        function testFilterPropertyValidation(testCase)
            % Test that invalid filter properties are rejected
            type = openminds.enum.Types.Person;

            % This should throw an error for invalid property
            testCase.verifyError(...
                @() kglist(type, 'filterProperty', 'invalidProperty', 'filterValue', 'test'), ...
                "OMKG:kglist:validator:InvalidPropertyName");
        end

        function testFilterPropertyWithoutValue(testCase)
            % Test that providing filterProperty without filterValue throws error
            type = openminds.enum.Types.Person;
            validProperty = omkg.test.api.KglistTest.getValidPropertyForType(type);

            testCase.verifyError(...
                @() kglist(type, 'filterProperty', validProperty, 'Client', testCase.MockClient), ...
                "OMKG:kglist:validator:FilterValueMissing");
        end

        function testFilterPropertyWithValue(testCase)
            % Test filtering with valid property and value
            type = openminds.enum.Types.Person;
            validProperty = omkg.test.api.KglistTest.getValidPropertyForType(type);

            [instances, ~] = kglist(type, ...
                'filterProperty', validProperty, ...
                'filterValue', 'testValue', ...
                'Client', testCase.MockClient);

            testCase.verifyNotEmpty(instances, 'Should return filtered instances');

            % Verify that the client was called with the correct filter
            expectedProperty = sprintf("%s%s", openminds.constant.PropertyIRIPrefix, validProperty);
            testCase.verifyTrue(testCase.MockClient.wasCalledWithOptionalParam('listInstances', 'filterProperty', expectedProperty));
            testCase.verifyTrue(testCase.MockClient.wasCalledWithOptionalParam('listInstances', 'filterValue', 'testValue'));
        end

        function testPaginationWithFromAndSize(testCase)
            % Test pagination functionality
            type = openminds.enum.Types.Person;
            fromValue = uint64(10);
            sizeValue = uint64(5);

            [instances, pager] = kglist(type, ...
                'from', fromValue, ...
                'size', sizeValue, ...
                'Client', testCase.MockClient);

            testCase.verifyNotEmpty(instances, 'Should return instances');
            testCase.verifyClass(pager, 'function_handle', 'Should return pager function');

            % Test that pager function works
            nextPageInstances = pager();
            testCase.verifyNotEmpty(nextPageInstances, 'Pager should return next page');
        end

        function testPaginationWithoutFrom(testCase)
            % A listing that starts at the default offset can still be paged
            type = openminds.enum.Types.Person;

            [instances, pager] = kglist(type, 'size', uint64(10), 'Client', testCase.MockClient);
            nextPageInstances = pager();

            testCase.verifyNotEmpty(nextPageInstances, 'Pager should return the next page');
            testCase.verifyTrue(testCase.MockClient.wasCalledWithOptionalParam(...
                'listInstances', 'from', uint64(numel(instances))), ...
                'Next page should start where the first page ended');
        end

        function testNextPageKeepsRequestOptions(testCase)
            % The next page is requested with the same space, stage,
            % filter, server and client as the first page
            type = openminds.enum.Types.Person;
            validProperty = omkg.test.api.KglistTest.getValidPropertyForType(type);
            expectedProperty = sprintf("%s%s", openminds.constant.PropertyIRIPrefix, validProperty);

            [instances, pager] = kglist(type, ...
                'space', 'some-space', ...
                'stage', 'IN_PROGRESS', ...
                'filterProperty', validProperty, ...
                'filterValue', 'testValue', ...
                'Server', ebrains.kg.enum.KGServer.PROD, ...
                'from', uint64(10), ...
                'size', uint64(5), ...
                'Client', testCase.MockClient);
            testCase.MockClient.clearCalls();

            pager();

            call = testCase.MockClient.getLastCallFor('listInstances');
            testCase.assertNotEmpty(call, 'Pager should request the next page from the same client');
            testCase.verifyEqual(call.options.requiredParams.space, "some-space")
            testCase.verifyEqual(call.options.requiredParams.stage, ebrains.kg.enum.KGStage.IN_PROGRESS)
            testCase.verifyEqual(call.options.optionalParams.filterProperty, expectedProperty)
            testCase.verifyEqual(call.options.optionalParams.filterValue, "testValue")
            testCase.verifyEqual(call.options.optionalParams.from, uint64(10 + numel(instances)))
            testCase.verifyEqual(call.options.optionalParams.size, uint64(5))
            testCase.verifyEqual(call.options.serverOptions.Server, ebrains.kg.enum.KGServer.PROD)
        end

        function testPagingThroughCappedPages(testCase)
            % The offset advances by what each page held, so a server that
            % returns fewer instances than asked for is paged through
            % completely
            type = openminds.enum.Types.Person;
            pagedClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            pagedClient.setPagedListResponse(...
                omkg.test.api.KglistTest.createSampleKgData(5), 'PageSizeCap', 2);

            [page, pager, numListed] = kglist(type, 'size', uint64(4), 'Client', pagedClient);
            numCollected = 0;
            numPages = 0;
            while numListed > 0
                numCollected = numCollected + numel(page);
                numPages = numPages + 1;
                [page, pager, numListed] = pager();
            end

            testCase.verifyEqual(numCollected, 5, 'Every instance should be listed exactly once');
            testCase.verifyEqual(numPages, 3, 'Expected pages of 2, 2 and 1 instances');
        end

        function testDocumentedPagingLoopListsEveryInstanceOnce(testCase)
            % The paging loop in the kglist help ends once the Knowledge
            % Graph lists nothing more, and lists every instance once
            type = openminds.enum.Types.Person;
            numInstances = 5;
            pagedClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            pagedClient.setPagedListResponse(...
                omkg.test.api.KglistTest.createSampleKgData(numInstances));

            % A pager that returns the same page again would loop for ever,
            % so the loop is bounded to fail instead of hanging
            maxPages = numInstances + 1;
            listedIds = strings(1, 0);
            numPages = 0;

            [people, nextPage, numListed] = kglist(type, 'size', uint64(2), 'Client', pagedClient);
            while numListed > 0 && numPages < maxPages
                listedIds = [listedIds, string({people.id})]; %#ok<AGROW>
                numPages = numPages + 1;
                [people, nextPage, numListed] = nextPage();
            end

            testCase.verifyEqual(numListed, 0, 'The loop should end once the listing is exhausted');
            testCase.verifyNumElements(listedIds, numInstances, ...
                'Every instance should be listed');
            testCase.verifyNumElements(unique(listedIds), numInstances, ...
                'No instance should be listed twice');
        end

        function testEmptyResponse(testCase)
            % Test handling of empty response from API
            type = openminds.enum.Types.Person;
            emptyClient = omkg.test.api.KglistTest.createMockClientWithEmptyResponse();

            [instances, pager] = kglist(type, 'Client', emptyClient);

            testCase.verifyEmpty(instances, 'Should return empty array for empty response');
            testCase.verifyClass(instances, type.ClassName, ...
                'An empty result must still be an array of the listed type');
            testCase.verifyClass(pager, 'function_handle', 'Should still return pager function');
        end

        function testSingleInstanceResponse(testCase)
            % Test handling when API returns single instance (not cell array)
            type = openminds.enum.Types.Person;
            singleClient = omkg.test.api.KglistTest.createMockClientWithSingleResponse();

            [instances, ~] = kglist(type, 'Client', singleClient);

            testCase.verifyNumElements(instances, 1, 'Should return single instance');
            testCase.verifyClass(instances, type.ClassName, 'Should be correct type');
        end

        function testMultipleInstancesResponse(testCase)
            % Test handling of multiple instances
            type = openminds.enum.Types.Person;
            multiClient = omkg.test.api.KglistTest.createMockClientWithMultipleResponse(3);

            [instances, ~] = kglist(type, 'Client', multiClient);

            testCase.verifyNumElements(instances, 3, 'Should return three instances');
            testCase.verifyClass(instances, type.ClassName, 'Should be correct type');
        end

        function testParameterizedTypes(testCase, validTypes)
            % Parameterized test for different valid types
            % Create type-specific mock client for this test
            typeSpecificClient = omkg.test.api.KglistTest.createMockClientForType(validTypes);

            [instances, pager] = kglist(validTypes, 'Client', typeSpecificClient);

            testCase.verifyNotEmpty(instances, 'Should return instances for any valid type');
            testCase.verifyClass(pager, 'function_handle', 'Should return pager function');
            testCase.verifyClass(instances, validTypes.ClassName, 'Should match expected type');
        end

        function testParameterizedPagination(testCase, paginationSizes)
            % Parameterized test for different pagination sizes
            type = openminds.enum.Types.Person;

            [instances, pager] = kglist(type, ...
                'from', uint64(0), ...
                'size', paginationSizes, ...
                'Client', testCase.MockClient);

            testCase.verifyNotEmpty(instances, 'Should return instances');
            testCase.verifyClass(pager, 'function_handle', 'Should return pager function');
        end
    end

    methods (Access = private)

        function [message, outputs] = captureConversionWarning(testCase, listFcn, numOutputs)
            % Call listFcn with the conversion warning suppressed and return
            % the message of that warning and the first numOutputs outputs
            % of listFcn. lastwarn records a warning whether or not it is
            % displayed.
            arguments
                testCase (1,1) matlab.unittest.TestCase
                listFcn (1,1) function_handle
                numOutputs (1,1) double {mustBeInteger, mustBePositive} = 1
                warningId (1,1) string = "OMKG:kglist:ConversionFailed"
            end
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture(warningId));

            lastwarn("");
            outputs = cell(1, numOutputs);
            [outputs{:}] = listFcn();
            [message, issuedId] = lastwarn();

            testCase.assertEqual(string(issuedId), warningId, ...
                'The conversion warning should be the last warning issued');
            message = string(message);
        end

        function [outerLine, innermostLine] = conversionFailureMessages(testCase, kgNode)
            % First line of the message of the error converting kgNode,
            % and of the innermost cause of that error
            outerLine = "";
            innermostLine = "";
            try
                omkg.internal.conversion.convertKgNode(kgNode);
            catch ME
                outerLine = string(strtok(ME.message, newline));
                while ~isempty(ME.cause)
                    ME = ME.cause{1};
                end
                innermostLine = string(strtok(ME.message, newline));
                return
            end
            testCase.assertFail('The node was expected to fail conversion');
        end
    end

    methods (Static)

        function mockClient = createMockClient()
            % Create a mock client that simulates the InstancesClient behavior
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();

            % Configure default behavior - return sample data
            sampleData = omkg.test.api.KglistTest.createSampleKgData(2);
            mockClient.setListResponse(sampleData);
        end

        function mockClient = createMockClientForType(type)
            % Create a mock client that returns data for specific type
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();

            % Create type-specific sample data
            sampleData = omkg.test.api.KglistTest.createSampleKgDataForType(type, 2);
            mockClient.setListResponse(sampleData);
        end

        function mockClient = createMockClientWithEmptyResponse()
            % Create mock client that returns empty data
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            mockClient.setListResponse([]);
        end

        function mockClient = createMockClientWithSingleResponse()
            % Create mock client that returns single instance
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            sampleData = omkg.test.api.KglistTest.createSampleKgData(1);
            mockClient.setListResponse(sampleData{1}); % Return struct, not cell
        end

        function mockClient = createMockClientWithMultipleResponse(numInstances)
            % Create mock client that returns specified number of instances
            mockClient = omkg.test.helper.mock.KGIntancesAPIMockClient();
            sampleData = omkg.test.api.KglistTest.createSampleKgData(numInstances);
            mockClient.setListResponse(sampleData);
        end

        function kgNode = createUnconvertableKgNode(shortId)
            % A DatasetVersion whose releaseDate carries a timestamp.
            % releaseDate accepts a date without a time, so its validator
            % rejects the value and the instance fails to convert.
            kgNode = struct(...
                'x_id', ['https://kg.ebrains.eu/api/instances/' shortId], ...
                'x_type', 'https://openminds.om-i.org/types/DatasetVersion', ...
                'https___openminds_om_i_org_props_releaseDate', '2018-02-26T07:00:47+00:00');
        end

        function sampleData = createSampleKgData(numInstances)
            % Create sample KG data for testing (Person type by default)
            sampleData = omkg.test.api.KglistTest.createSampleKgDataForType(openminds.enum.Types.Person, numInstances);
        end

        function sampleData = createSampleKgDataForType(type, numInstances)
            % Create sample KG data for specific type
            sampleData = cell(1, numInstances);

            % Get type-specific information
            typeInfo = omkg.test.api.KglistTest.getTypeInfo(type);

            for i = 1:numInstances
                sampleData{i} = struct(...
                    'x_id', sprintf('test-%s-id-%d', lower(typeInfo.name), i), ...
                    'x_type', typeInfo.iri, ...
                    typeInfo.sampleFields{:});
            end
        end

        function typeInfo = getTypeInfo(type)
            % Get type-specific information for creating mock data
            switch type
                case openminds.enum.Types.Person
                    typeInfo = struct(...
                        'name', 'person', ...
                        'iri', 'https://openminds.ebrains.eu/core/Person', ...
                        'sampleFields', {{'givenName', sprintf('TestPerson%d', randi(100)), ...
                                        'familyName', 'TestFamily'}});
                case openminds.enum.Types.Dataset
                    typeInfo = struct(...
                        'name', 'dataset', ...
                        'iri', 'https://openminds.ebrains.eu/core/Dataset', ...
                        'sampleFields', {{'fullName', sprintf('TestDataset%d', randi(100)), ...
                                        'description', 'A test dataset for unit testing'}});
                otherwise
                    % Todo: this is invalid
                    % Fallback for unknown types
                    typeInfo = struct(...
                        'name', 'unknown', ...
                        'iri', sprintf('https://openminds.ebrains.eu/core/%s', type.ClassName), ...
                        'sampleFields', {{'name', sprintf('Test%s%d', type.ClassName, randi(100))}});
            end
        end

        function validProperty = getValidPropertyForType(type)
            % Get a valid property name for the given type
            % This is a helper to avoid hardcoding property names
            instanceProps = properties(feval(type.ClassName));
            if ~isempty(instanceProps)
                validProperty = string(instanceProps{1});
            else
                validProperty = "givenName"; % Fallback
            end
        end
    end
end
