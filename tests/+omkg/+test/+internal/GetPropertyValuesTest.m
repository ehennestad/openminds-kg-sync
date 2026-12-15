classdef GetPropertyValuesTest < matlab.unittest.TestCase
% GetPropertyValuesTest - Unit tests for omkg.internal.getPropertyValues
%
%   The function decides which of an instance's properties carry a value
%   worth copying onto another instance. The cases below are the shapes an
%   unset openMINDS property takes, and empty text.

    methods (TestClassSetup)
        function setupEnvironment(testCase)
            testCase.applyFixture(omkg.test.fixtures.KgOpenMindsVersionFixture());
        end
    end

    methods (Test)
        function testUnsetScalarStringIsLeftOut(testCase)
            % An unset scalar text property holds an empty string array.
            term = openminds.controlledterms.Species();
            term.name = "Mus musculus";

            [names, values] = omkg.internal.getPropertyValues(term);

            testCase.verifyEqual(names, {'name'})
            testCase.verifyEqual(values, {"Mus musculus"})
        end

        function testUnsetListIsLeftOut(testCase)
            % An unset list text property is an empty string array as well.
            term = openminds.controlledterms.Species();
            term.name = "Mus musculus";

            names = omkg.internal.getPropertyValues(term);

            testCase.verifyFalse(any(strcmp(names, 'synonym')))
        end

        function testPopulatedListIsKept(testCase)
            term = openminds.controlledterms.Species();
            term.name = "Mus musculus";
            term.synonym = ["mouse", "house mouse"];

            [names, values] = omkg.internal.getPropertyValues(term);

            testCase.verifyEqual(sort(names), sort({'name', 'synonym'}))
            testCase.verifyEqual(values{strcmp(names, 'synonym')}, ["mouse", "house mouse"])
        end

        function testEmptyTextIsLeftOut(testCase)
            % "" holds no text, so it is not copied onto another instance.
            term = openminds.controlledterms.Species();
            term.name = "Mus musculus";
            term.definition = "";

            names = omkg.internal.getPropertyValues(term);

            testCase.verifyFalse(any(strcmp(names, 'definition')))
        end

        function testMissingStringIsLeftOut(testCase)
            term = openminds.controlledterms.Species();
            term.name = "Mus musculus";
            term.definition = string(missing);

            names = omkg.internal.getPropertyValues(term);

            testCase.verifyFalse(any(strcmp(names, 'definition')))
        end
    end
end
