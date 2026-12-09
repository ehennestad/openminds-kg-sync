classdef ConvertKgNodeTest < matlab.unittest.TestCase
    % ConvertKgNodeTest - Unit tests for convertKgNode function
    %
    % This test suite covers the conversion of Knowledge Graph nodes to
    % openMINDS format, including edge cases and error handling.

    properties (TestParameter)
        % The two spellings of a zero UTC offset, each with a three-digit
        % fraction of a second
        zeroOffsetTimestamps = struct( ...
            "Zulu", '2019-06-20T22:31:29.186Z', ...
            "NumericOffset", '2019-06-20T22:31:29.186+00:00')
    end

    methods (TestClassSetup)
        function setupTestEnvironment(testCase) %#ok<MANU>
            % Ensure openMINDS environment is available
            omkg.internal.checkEnvironment();
        end
    end

    %% Date and date-time text
    methods (Test)
        function testDateTimeTextWithOffsetIsRead(testCase)
            % The Knowledge Graph writes timestamps with fractional seconds
            % and a UTC offset. The value must land in the datetime
            % property as the instant it names.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/validation-1', ...
                'x_type', {{'https://openminds.om-i.org/types/ModelValidation'}}, ...
                'https___openminds_om_i_org_props_startTime', '2019-06-20T22:31:29.186210+00:00');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            expected = datetime(2019, 6, 20, 22, 31, 29.186210, 'TimeZone', 'UTC');
            % The text carries microseconds, so the tolerance must be finer
            % than the 210 microseconds lost if they were truncated.
            testCase.verifyEqual(seconds(omNode.startTime - expected), 0, "AbsTol", 1e-6);
        end

        function testDateTextIsRead(testCase)
            % A date-only property given a date as text.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/dataset-version-1', ...
                'x_type', {{'https://openminds.om-i.org/types/DatasetVersion'}}, ...
                'https___openminds_om_i_org_props_releaseDate', '2023-05-05');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyEqual(omNode.releaseDate, datetime(2023, 5, 5));
        end

        function testThreeDigitFractionIsReadAsUtcInstant(testCase, zeroOffsetTimestamps)
            % Text with three fractional digits, fewer than the six of the
            % parser's offset format, still names the instant to the
            % millisecond, in UTC.
            kgNode = testCase.createModelValidationKgNode(zeroOffsetTimestamps);

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.assertEqual(omNode.startTime.TimeZone, 'UTC');
            expected = datetime(2019, 6, 20, 22, 31, 29, 186, "TimeZone", "UTC");
            testCase.verifyEqual(seconds(omNode.startTime - expected), 0, "AbsTol", 1e-6);
        end

        function testZuluSuffixIsRead(testCase)
            % "Z" names the same zero offset as "+00:00".
            kgNode = testCase.createModelValidationKgNode('2019-06-20T22:31:29Z');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            expected = datetime(2019, 6, 20, 22, 31, 29, 'TimeZone', 'UTC');
            testCase.verifyEqual(omNode.startTime, expected);
        end

        function testOffsetIsAppliedNotIgnored(testCase)
            % A value two hours ahead of UTC names an instant two hours
            % earlier in UTC, so the offset must shift the time rather than
            % be dropped.
            kgNode = testCase.createModelValidationKgNode('2019-06-20T22:31:29+02:00');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            expected = datetime(2019, 6, 20, 20, 31, 29, 'TimeZone', 'UTC');
            testCase.verifyEqual(omNode.startTime, expected);
        end

        function testDateTimeTextWithoutOffsetHasNoTimeZone(testCase)
            % Text that names no offset names no instant, so the value stays
            % unzoned rather than being read as UTC.
            kgNode = testCase.createModelValidationKgNode('2019-06-20T22:31:29');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyEmpty(omNode.startTime.TimeZone);
            testCase.verifyEqual(omNode.startTime, datetime(2019, 6, 20, 22, 31, 29));
        end

        function testUnreadableDateTextNamesTheInstance(testCase)
            % Date text the parser cannot read is reported as a failed
            % conversion naming the instance, so a caller converting a page
            % can say which instance it left out, and naming the property
            % and the text, since an instance can carry several date-time
            % properties. The cause is the datetime error, which says why
            % the text was not read.
            kgNode = testCase.createModelValidationKgNode('not-a-timestamp');

            conversionError = testCase.verifyConversionFails(kgNode);

            testCase.verifySubstring(conversionError.message, 'validation-1');
            testCase.verifySubstring(conversionError.message, 'property "startTime"');
            testCase.verifySubstring(conversionError.message, '"not-a-timestamp"');
            testCase.assertNumElements(conversionError.cause, 1);
            testCase.verifyEqual(conversionError.cause{1}.identifier, ...
                'MATLAB:datetime:UnrecognizedDateStringSuggestLocale');
        end

        function testTimeOnlyTextIsReportedAsFailedConversion(testCase)
            % openMINDS documents a time without a date as a valid startTime,
            % but no parser format reads that form, so it is reported with
            % the instance that carried it instead of aborting the caller.
            kgNode = testCase.createModelValidationKgNode('16:00:00+00:00');

            testCase.verifyConversionFails(kgNode);
        end

        function testTimeOnlyTextWithoutOffsetIsDatedOnCurrentDay(testCase)
            % parseIsoDateTime has no time-only format, so "16:00:00" falls
            % through to datetime's own format guessing, which reads it as
            % HH:mm:ss on the current day. The stored date is therefore the
            % day of conversion, not a date the Knowledge Graph holds. The
            % day is read before and after converting so that a conversion
            % that crosses midnight still passes.
            dayBefore = datetime("today");
            kgNode = testCase.createModelValidationKgNode('16:00:00');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            dayAfter = datetime("today");
            testCase.verifyEmpty(omNode.startTime.TimeZone);
            testCase.verifyEqual(timeofday(omNode.startTime), hours(16));
            startDay = dateshift(omNode.startTime, "start", "day");
            testCase.verifyTrue(ismember(startDay, [dayBefore, dayAfter]), ...
                "Expected the time to be placed on the day of conversion.");
        end

        function testTimestampForDateOnlyPropertyKeepsValidatorCause(testCase)
            % releaseDate accepts a date without a time, so a timestamp is
            % rejected by the property validator. The rejection survives as
            % the cause, which is what names the problem to the user.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/model-version-1', ...
                'x_type', {{'https://openminds.om-i.org/types/ModelVersion'}}, ...
                'https___openminds_om_i_org_props_releaseDate', ...
                    '2019-06-20T22:31:29.186210+00:00');

            conversionError = testCase.verifyConversionFails(kgNode);

            testCase.verifyEqual(conversionError.cause{1}.identifier, ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidDate');
        end
    end

    %% Legacy property names
    methods (Test)
        function testLegacyNameIsReadWhenItIsTheOnlyCopy(testCase)
            % An embedded Contribution on the Knowledge Graph carries its
            % required type under the pre-v4 name "contributionType".
            typeIRI = 'https://openminds.om-i.org/instances/contributionType/acquisition';
            contribution = struct(...
                'x_type', {{'https://openminds.om-i.org/types/Contribution'}}, ...
                'https___openminds_om_i_org_props_contributionType', struct('x_id', typeIRI));
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/dataset-version-2', ...
                'x_type', {{'https://openminds.om-i.org/types/DatasetVersion'}}, ...
                'https___openminds_om_i_org_props_otherContribution', contribution);

            omNode = testCase.verifyWarningFree(@() omkg.internal.conversion.convertKgNode(kgNode));

            testCase.assertNumElements(omNode.otherContribution, 1);
            testCase.verifyNotEmpty(omNode.otherContribution(1).type);
        end

        function testCurrentNameWinsWhenBothArePresent(testCase)
            % A FileRepository carrying a value under both "repositoryType"
            % and "type" keeps the value under "type" and drops the legacy
            % copy without a warning. The two links name different library
            % instances, so the test can tell which one was kept.
            currentKgIri = 'https://kg.ebrains.eu/api/instances/00000000-0000-4000-8000-000000000011';
            legacyKgIri = 'https://kg.ebrains.eu/api/instances/00000000-0000-4000-8000-000000000012';
            cache = testCase.useOpenMindsIdentityWithTemporaryCache();
            cache.record(string(currentKgIri), ...
                "https://openminds.om-i.org/instances/fileRepositoryType/swift");
            cache.record(string(legacyKgIri), ...
                "https://openminds.om-i.org/instances/fileRepositoryType/s3");
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/repository-1', ...
                'x_type', {{'https://openminds.om-i.org/types/FileRepository'}}, ...
                'https___openminds_om_i_org_props_IRI', 'https://data-proxy.ebrains.eu/api/v1/buckets/d-1', ...
                'https___openminds_om_i_org_props_repositoryType', struct('x_id', legacyKgIri), ...
                'https___openminds_om_i_org_props_type', struct('x_id', currentKgIri));

            omNode = testCase.verifyWarningFree(@() omkg.internal.conversion.convertKgNode(kgNode));

            testCase.verifyClass(omNode.type, 'openminds.controlledterms.FileRepositoryType')
            testCase.verifyTrue(endsWith(string(omNode.type.id), "/fileRepositoryType/swift"), ...
                'The value under the current name should be kept, not the legacy copy')
        end

        function testLegacyDateIsReadIntoDateProperty(testCase)
            % A ScholarlyArticle on the Knowledge Graph carries its
            % publication date only under "datePublished". The text is
            % renamed to "publicationDate" and read as a date.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/article-1', ...
                'x_type', {{'https://openminds.om-i.org/types/ScholarlyArticle'}}, ...
                'https___openminds_om_i_org_props_datePublished', '2021-03-04');

            omNode = testCase.verifyWarningFree(@() omkg.internal.conversion.convertKgNode(kgNode));

            testCase.verifyEqual(omNode.publicationDate, datetime(2021, 3, 4));
        end

        function testLegacyTextIsReadIntoStringProperty(testCase)
            % A LivePaperSection on the Knowledge Graph carries its type
            % only under "sectionType".
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/live-paper-section-1', ...
                'x_type', {{'https://openminds.om-i.org/types/LivePaperSection'}}, ...
                'https___openminds_om_i_org_props_sectionType', 'section_custom');

            omNode = testCase.verifyWarningFree(@() omkg.internal.conversion.convertKgNode(kgNode));

            testCase.verifyEqual(omNode.type, "section_custom");
        end

        function testUnmappedLegacyNameIsStillReported(testCase)
            % A name with no v4 counterpart keeps the unsupported-property
            % warning, so nothing is dropped in silence.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/dataset-version-3', ...
                'x_type', {{'https://openminds.om-i.org/types/DatasetVersion'}}, ...
                'https___openminds_om_i_org_props_type', struct('x_id', 'https://kg.ebrains.eu/api/instances/x'));

            testCase.verifyWarning(@() omkg.internal.conversion.convertKgNode(kgNode), ...
                'OMKG:ConvertKgNode:UnsupportedProperty');
        end

        function testLegacyNameWinsWhenCurrentNameIsNull(testCase)
            % The Knowledge Graph writes an unset property as an explicit
            % null, which jsondecode reads as []. The current name holding
            % one carries no value, so the legacy copy is the one that
            % survives.
            typeIRI = 'https://openminds.om-i.org/instances/fileRepositoryType/swift';
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/repository-2', ...
                'x_type', {{'https://openminds.om-i.org/types/FileRepository'}}, ...
                'https___openminds_om_i_org_props_IRI', 'https://data-proxy.ebrains.eu/api/v1/buckets/d-2', ...
                'https___openminds_om_i_org_props_repositoryType', struct('x_id', typeIRI));
            kgNode.https___openminds_om_i_org_props_type = [];

            omNode = testCase.verifyWarningFree(@() omkg.internal.conversion.convertKgNode(kgNode));

            testCase.verifyNotEmpty(omNode.type);
        end

        function testRenamedPropertyReportsTheNameItArrivedUnder(testCase)
            % A caller that reports a property back to the user needs the
            % name the payload carried, not the name it was renamed to.
            typeIRI = 'https://openminds.om-i.org/instances/contributionType/acquisition';
            kgNode = struct('repositoryType', struct('x_id', typeIRI));

            [mappedNode, renamedFrom] = ...
                omkg.internal.conversion.mapLegacyPropertyNames(kgNode, "FileRepository");

            testCase.verifyFalse(isfield(mappedNode, 'repositoryType'));
            testCase.verifyTrue(isfield(mappedNode, 'type'));
            testCase.verifyEqual(renamedFrom.type, "repositoryType");
        end

        function testNodeOfUntabledTypeIsLeftAlone(testCase)
            % A type the table does not name keeps every property it has,
            % and nothing is reported as renamed.
            kgNode = struct('givenName', 'Ada');

            [mappedNode, renamedFrom] = ...
                omkg.internal.conversion.mapLegacyPropertyNames(kgNode, "Person");

            testCase.verifyEqual(mappedNode, kgNode);
            testCase.verifyEmpty(fieldnames(renamedFrom));
        end
    end

    %% Basic Conversion Tests
    methods (Test)
        function testConvertSimpleNode(testCase)
            % Test conversion of a simple node with basic properties
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                'https___openminds_ebrains_eu_vocab_givenName', 'John', ...
                'https___openminds_ebrains_eu_vocab_familyName', 'Doe');

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Converted node should be an openMINDS schema object');
            testCase.verifyTrue(strcmp(omNode.id, kgNode.x_id), ...
                'ID should be preserved');
        end

        function testConvertMultipleNodes(testCase)
            % Test conversion of multiple nodes in one call
            kgNodes = [...
                struct('x_id', 'https://kg.ebrains.eu/api/instances/test-1', ...
                       'x_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                       'https___openminds_ebrains_eu_vocab_givenName', 'John'), ...
                struct('x_id', 'https://kg.ebrains.eu/api/instances/test-2', ...
                       'x_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                       'https___openminds_ebrains_eu_vocab_givenName', 'Jane')];

            omNodes = omkg.internal.conversion.convertKgNode(kgNodes);

            testCase.verifyEqual(numel(omNodes), 2, ...
                'Should return same number of nodes');
        end

        function testConvertNodeWithUnsupportedProperty(testCase)
            % Test that unsupported properties trigger warnings
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___openminds_ebrains_eu_vocab_givenName', 'John', ...
                'https___openminds_ebrains_eu_vocab_unsupportedProperty', 'value');

            testCase.verifyWarning(...
                @() omkg.internal.conversion.convertKgNode(kgNode), ...
                'OMKG:ConvertKgNode:UnsupportedProperty', ...
                'Unsupported properties should trigger warning');
        end

        function testConvertNodeWithAtFormKeywords(testCase)
            % Test that nodes with at_-form keywords (at_id, at_type) convert
            % identically to nodes with jsondecode's x_-form keywords
            linkedNode = struct('at_id', 'https://kg.ebrains.eu/api/instances/linked-123');
            kgNode = struct(...
                'at_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'at_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                'https___openminds_ebrains_eu_vocab_givenName', 'John', ...
                'https___openminds_ebrains_eu_vocab_contactInformation', linkedNode);

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyClass(omNode, 'openminds.core.Person')
            testCase.verifyEqual(string(omNode.id), string(kgNode.at_id))
            testCase.verifyEqual(omNode.givenName, "John")
            testCase.verifyEqual(string(omNode.contactInformation.id), string(linkedNode.at_id), ...
                'Linked node should become an unresolved reference with the given id');
        end
    end

    %% Error Handling Tests
    methods (Test)
        function testConvertInvalidNodeType(testCase)
            % Test conversion with invalid node type
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://invalid.type/DoesNotExist');

            testCase.verifyError(...
                @() omkg.internal.conversion.convertKgNode(kgNode), ...
                'OPENMINDS_MATLAB:Validators:InvalidOpenMINDSIRI', ...
                'Should error on invalid type');
        end

        function testConvertWithWrongReferenceNodeType(testCase)
            % Test that providing wrong reference node type throws error
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', 'John');

            % Create a reference node of different type
            wrongReferenceNode = openminds.core.Organization(...
                'id', 'https://kg.ebrains.eu/api/instances/org-123');

            testCase.verifyError(...
                @() omkg.internal.conversion.convertKgNode(kgNode, wrongReferenceNode), ...
                'OMKG:ConvertKgNode:ReferenceNodeWrongType', ...
                'Should error when reference node type does not match');
        end

        function testConvertWithEmbeddedNodeError(testCase)
            % An embedded node that fails to convert is reported by the
            % class it was meant to become and the property of the
            % enclosing instance it was meant to fill, not by a type IRI.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/parent-123', ...
                'x_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                'https___openminds_ebrains_eu_vocab_givenName', 'John', ...
                'https___openminds_ebrains_eu_vocab_affiliation', ...
                    testCase.createAffiliationKgNode('Test'));

            try
                omkg.internal.conversion.convertKgNode(kgNode);
                testCase.verifyFail('Should have thrown an error');
            catch ME
                testCase.verifyEqual(ME.identifier, ...
                    'OMKG:ConvertKGNode:ConversionFailed')
                testCase.verifyEqual(ME.message, sprintf(...
                    ['Failed to create embedded instance of type %s for ', ...
                    'property "affiliation" of %s (%s).'], ...
                    testCase.classNameOf("Affiliation"), ...
                    testCase.classNameOf("Person"), kgNode.x_id))
                testCase.verifyNotEmpty(ME.cause, ...
                    'The error from openMINDS should be kept as the cause')
            end
        end

        function testEmbeddedFailureInListNamesTheElement(testCase)
            % When the property holds a list, the message must say which
            % element failed, indexed the way it is in MATLAB. The first
            % affiliation converts, so the failure is the second.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/parent-123', ...
                'x_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                'https___openminds_ebrains_eu_vocab_givenName', 'John', ...
                'https___openminds_ebrains_eu_vocab_affiliation', [...
                    testCase.createAffiliationKgNode(struct(...
                        'x_id', 'https://kg.ebrains.eu/api/instances/org-123')), ...
                    testCase.createAffiliationKgNode('Test')]);

            try
                omkg.internal.conversion.convertKgNode(kgNode);
                testCase.verifyFail('Should have thrown an error');
            catch ME
                testCase.verifyEqual(ME.identifier, ...
                    'OMKG:ConvertKGNode:ConversionFailed')
                testCase.verifySubstring(ME.message, 'property "affiliation(2)"', ...
                    'Message should say which element of the list failed')
            end
        end

        function testNestedEmbeddedFailureGivesPropertyPath(testCase)
            % A node embedded inside an embedded node is located by the
            % property path from the enclosing Knowledge Graph instance,
            % since the nodes in between carry no identifier of their own.
            % Here a property value list holds numerical properties, each
            % holding a quantitative value. The second quantitative value
            % has three uncertainty values where the model allows two.
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/list-456', ...
                'x_type', {{'https://openminds.ebrains.eu/core/PropertyValueList'}}, ...
                'https___openminds_ebrains_eu_vocab_propertyValuePair', [...
                    testCase.createNumericalPropertyKgNode('temperature', ...
                        testCase.createQuantitativeValueKgNode(21, [0.5 0.5])), ...
                    testCase.createNumericalPropertyKgNode('humidity', ...
                        testCase.createQuantitativeValueKgNode(40, [1 2 3]))]);

            try
                omkg.internal.conversion.convertKgNode(kgNode);
                testCase.verifyFail('Should have thrown an error');
            catch ME
                testCase.verifyEqual(ME.identifier, ...
                    'OMKG:ConvertKGNode:ConversionFailed')
                testCase.verifyEqual(ME.message, sprintf(...
                    ['Failed to create embedded instance of type %s for property ', ...
                    '"propertyValuePair(2).value" of %s (%s).'], ...
                    testCase.classNameOf("QuantitativeValue"), ...
                    testCase.classNameOf("PropertyValueList"), kgNode.x_id))
            end
        end

        function testTopLevelFailureNamesClassAndIdentifier(testCase)
            % A Knowledge Graph instance that fails to convert is named by
            % its openMINDS class and its identifier.
            kgNode = testCase.createAffiliationKgNode('Test');
            kgNode.x_id = 'https://kg.ebrains.eu/api/instances/affiliation-789';

            try
                omkg.internal.conversion.convertKgNode(kgNode);
                testCase.verifyFail('Should have thrown an error');
            catch ME
                testCase.verifyEqual(ME.identifier, ...
                    'OMKG:ConvertKGNode:ConversionFailed')
                testCase.verifyEqual(ME.message, sprintf(...
                    'Failed to create instance of type %s with identifier "%s".', ...
                    testCase.classNameOf("Affiliation"), kgNode.x_id))
            end
        end
    end

    %% Linked Node Tests
    methods (Test)
        function testConvertWithLinkedNode(testCase)
            % Test conversion of node with linked references
            linkedNode = struct('x_id', 'https://kg.ebrains.eu/api/instances/linked-123');

            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', {{'https://openminds.ebrains.eu/core/Person'}}, ...
                'https___openminds_ebrains_eu_vocab_givenName', 'John', ...
                'https___openminds_ebrains_eu_vocab_contactInformation', linkedNode);

            % Should create unresolved node reference
            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should create valid node even with unresolved links');

            linkedInstance = omNode.contactInformation;
            testCase.verifyEqual(string(linkedInstance.id), string(linkedNode.x_id))
            testCase.verifyTrue(linkedInstance.isReference(), ...
                'A linked node must be an explicit reference so it is resolved later and never saved as an empty node');
            testCase.verifyEqual(string(omNode.getUnresolvedLinkIdentifiers()), string(linkedNode.x_id), ...
                'The linked node should be reported as an unresolved link');
        end

        function testConvertLinksMixingControlledAndUnknownInstances(testCase)
            % A property such as studyTarget can hold a controlled term next
            % to an instance that exists only in the Knowledge Graph. Each
            % link is decided on its own: the controlled term becomes the
            % library instance, the other a reference. A link resolver may
            % not change the identifier of a reference, so this is the
            % only point where the controlled term can take its openMINDS
            % identity.
            epilepsyModelKgIri = 'https://kg.ebrains.eu/api/instances/ec1d39f3-411e-4a19-846b-e7a6d5a13306';
            unknownKgIri = 'https://kg.ebrains.eu/api/instances/00000000-0000-4000-8000-000000000001';
            cache = testCase.useOpenMindsIdentityWithTemporaryCache();
            cache.record(string(epilepsyModelKgIri), ...
                "https://openminds.om-i.org/instances/diseaseModel/epilepsyModel");
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/DatasetVersion', ...
                'https___openminds_ebrains_eu_vocab_studyTarget', ...
                    [struct('x_id', epilepsyModelKgIri), struct('x_id', unknownKgIri)]);

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            studyTargets = omNode.studyTarget;
            testCase.verifyEqual(numel(studyTargets), 2)

            controlledTerm = studyTargets(1).Instance;
            testCase.verifyClass(controlledTerm, 'openminds.controlledterms.DiseaseModel')
            testCase.verifyFalse(controlledTerm.isReference(), ...
                'A controlled term known to the identifier map should be the library instance')
            testCase.verifyTrue(endsWith(string(controlledTerm.id), "/diseaseModel/epilepsyModel"), ...
                'The library instance carries its openMINDS identifier')

            unknownInstance = studyTargets(2).Instance;
            testCase.verifyTrue(unknownInstance.isReference(), ...
                'A link not known to the identifier map stays a reference')
            testCase.verifyEqual(string(unknownInstance.id), string(unknownKgIri))

            testCase.verifyEqual(string(omNode.getUnresolvedLinkIdentifiers()), string(unknownKgIri), ...
                'Only the unknown link should remain unresolved')
        end

        function testControlledTermMissingFromLibraryStaysAReference(testCase)
            % The Knowledge Graph can hold a controlled term the local
            % library does not. Rather than fail the parent, the link
            % keeps its KG identifier and is resolved by download.
            kgIri = 'https://kg.ebrains.eu/api/instances/00000000-0000-4000-8000-00000000abcd';
            cache = testCase.useOpenMindsIdentityWithTemporaryCache();
            cache.record(string(kgIri), ...
                "https://openminds.om-i.org/instances/species/notAnInstanceInTheLibrary");
            kgNode = testCase.createSubjectKgNode(kgIri);

            omNode = testCase.verifyWarning(...
                @() omkg.internal.conversion.convertKgNode(kgNode), ...
                'OMKG:ConvertKgNode:ControlledInstanceNotInLibrary');

            testCase.verifyEqual(string(omNode.getUnresolvedLinkIdentifiers()), string(kgIri))
        end

        function testUnderKgIdentityPolicyLinksStayReferences(testCase)
            % Under "kg" identity the lookup is never consulted, even for a
            % term it holds, so every link keeps its KG identifier.
            kgIri = 'https://kg.ebrains.eu/api/instances/species-uuid';
            cache = testCase.useOpenMindsIdentityWithTemporaryCache();
            cache.record(string(kgIri), "https://openminds.om-i.org/instances/species/musMusculus");
            omkg.setpref("ControlledInstanceIdentity", "kg");

            omNode = omkg.internal.conversion.convertKgNode(testCase.createSubjectKgNode(kgIri));

            testCase.verifyEqual(string(omNode.getUnresolvedLinkIdentifiers()), string(kgIri))
        end

        function testConvertWithEmbeddedNode(testCase)
            % Test conversion of node with embedded child nodes
            embeddedNode = struct(...
                'x_type', 'https://openminds.ebrains.eu/core/Affiliation', ...
                'https___schema_org_memberOf', struct(...
                    'x_id', 'https://kg.ebrains.eu/api/instances/org-123'));

            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', 'John', ...
                'https___schema_org_affiliation', embeddedNode);

            % Should recursively convert embedded nodes
            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should handle embedded nodes');
        end

        function testConvertWithCellArrayOfLinkedNodes(testCase)
            % Test conversion with multiple linked nodes
            linkedNodes = {
                struct('x_id', 'https://kg.ebrains.eu/api/instances/linked-1')
                struct('x_id', 'https://kg.ebrains.eu/api/instances/linked-2')
            };

            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', 'John', ...
                'https___schema_org_affiliation', {linkedNodes});

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should handle arrays of linked nodes');
        end
    end

    %% Property Type Conversion Tests
    methods (Test)
        function testConvertCharProperty(testCase)
            % Test conversion of char properties
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', char('John'));

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should handle char properties');
        end

        function testConvertCharWithConversionPreference(testCase)
            % Test char to string conversion when preference is set
            originalPref = getpref('omkg', 'ConvertChar', false);
            setpref('omkg', 'ConvertChar', true);

            cleanupObj = onCleanup(@() setpref('omkg', 'ConvertChar', originalPref));

            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', char('John'));

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should convert char to string when preference is set');
        end

        function testConvertNumericProperty(testCase)
            % Test conversion of numeric properties
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/QuantitativeValue', ...
                'https___schema_org_value', 42.5);

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should handle numeric properties');
        end
    end

    %% Reference Node Tests
    methods (Test)
        function testConvertWithValidReferenceNode(testCase)
            % Test updating an existing node via reference
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', 'John', ...
                'https___schema_org_familyName', 'Doe');

            % Create reference node first
            referenceNode = openminds.core.Person(...
                'id', 'https://kg.ebrains.eu/api/instances/test-123');

            omNode = omkg.internal.conversion.convertKgNode(kgNode, referenceNode);

            testCase.verifyEqual(omNode, referenceNode, ...
                'Should return the same reference node');
            testCase.verifyTrue(isa(omNode, 'openminds.core.Person'), ...
                'Should maintain correct type');
        end
    end

    %% Edge Cases
    methods (Test)
        function testConvertWithEmptyCellArray(testCase)
            % Test conversion with empty cell array properties
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/test-123', ...
                'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                'https___schema_org_givenName', 'John', ...
                'https___schema_org_affiliation', {{}});

            omNode = omkg.internal.conversion.convertKgNode(kgNode);

            testCase.verifyTrue(isa(omNode, 'openminds.Node'), ...
                'Should handle empty cell arrays');
        end

        function testConvertCellArrayOfNodes(testCase)
            % Test that cell array input is handled correctly
            kgNodes = {
                struct('x_id', 'https://kg.ebrains.eu/api/instances/test-1', ...
                       'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                       'https___schema_org_givenName', 'John')
                struct('x_id', 'https://kg.ebrains.eu/api/instances/test-2', ...
                       'x_type', 'https://openminds.ebrains.eu/core/Person', ...
                       'https___schema_org_givenName', 'Jane')
            };

            omNodes = omkg.internal.conversion.convertKgNode(kgNodes);

            testCase.verifyGreaterThanOrEqual(numel(omNodes), 2, ...
                'Should convert all nodes from cell array');
        end
    end

    methods (Access = private)
        function conversionError = verifyConversionFails(testCase, kgNode)
            % Convert the node, verify it fails, and return the error so the
            % caller can inspect its message and cause
            try
                omkg.internal.conversion.convertKgNode(kgNode);
                conversionError = MException.empty();
            catch conversionError
                % Returned to the caller for inspection
            end
            testCase.assertNotEmpty(conversionError, ...
                'Expected convertKgNode to error');
            testCase.verifyEqual(conversionError.identifier, ...
                'OMKG:ConvertKGNode:ConversionFailed');
        end

        function cache = useOpenMindsIdentityWithTemporaryCache(testCase)
            % Select the "openminds" identity policy against a temporary
            % cache file, with the user's real preferences restored after.
            import matlab.unittest.fixtures.TemporaryFolderFixture
            testCase.applyFixture(omkg.test.fixtures.PreferencesFixture());
            omkg.setpref("ControlledInstanceIdentity", "openminds");
            tempFolder = testCase.applyFixture(TemporaryFolderFixture);
            cache = omkg.internal.ControlledInstanceCache.instance(...
                'Reset', true, 'File', fullfile(tempFolder.Folder, "cache.json"));
            testCase.addTeardown(@() ...
                omkg.internal.ControlledInstanceCache.instance('Reset', true));
        end
    end

    methods (Static, Access = private)
        function kgNode = createModelValidationKgNode(startTimeText)
            % A ModelValidation payload carrying startTime as the given text
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/validation-1', ...
                'x_type', {{'https://openminds.om-i.org/types/ModelValidation'}}, ...
                'https___openminds_om_i_org_props_startTime', startTimeText);
        end

        function kgNode = createSubjectKgNode(speciesKgIri)
            kgNode = struct(...
                'x_id', 'https://kg.ebrains.eu/api/instances/subject-1', ...
                'x_type', {{'https://openminds.om-i.org/types/Subject'}}, ...
                'https___openminds_ebrains_eu_vocab_lookupLabel', 'mouse1', ...
                'https___openminds_ebrains_eu_vocab_species', struct('x_id', char(speciesKgIri)));
        end

        function kgNode = createAffiliationKgNode(memberOf)
            % An affiliation whose memberOf is the given value: a link to
            % an organization converts, text such as 'Test' does not.
            kgNode = struct(...
                'x_type', 'https://openminds.ebrains.eu/core/Affiliation', ...
                'https___openminds_ebrains_eu_vocab_memberOf', memberOf);
        end

        function kgNode = createNumericalPropertyKgNode(name, value)
            % A numerical property holding the given quantitative value node
            kgNode = struct(...
                'x_type', 'https://openminds.ebrains.eu/core/NumericalProperty', ...
                'https___openminds_ebrains_eu_vocab_name', name, ...
                'https___openminds_ebrains_eu_vocab_value', value);
        end

        function kgNode = createQuantitativeValueKgNode(value, uncertainty)
            % A quantitative value; the model allows exactly two
            % uncertainty values, so any other number fails to convert.
            kgNode = struct(...
                'x_type', 'https://openminds.ebrains.eu/core/QuantitativeValue', ...
                'https___openminds_ebrains_eu_vocab_value', value, ...
                'https___openminds_ebrains_eu_vocab_uncertainty', uncertainty);
        end

        function className = classNameOf(typeName)
            % The openMINDS class of a type, as the active model defines it
            typeEnum = openminds.enum.Types(char(typeName));
            className = typeEnum.ClassName;
        end
    end
end
