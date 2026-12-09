classdef KgOpenMindsVersionFixture < matlab.unittest.fixtures.Fixture
% KgOpenMindsVersionFixture - Activate the openMINDS version the KG is pinned to
%
%   omkg.internal.checkEnvironment refuses to run unless the active
%   openMINDS_MATLAB model version matches the KgOpenMINDSVersion
%   preference, and never switches it. Tests that reach checkEnvironment
%   apply this fixture to make that switch explicitly. It also runs
%   checkEnvironment once so the KG link resolver is registered.
%
%   Teardown restores the model version that was active when the fixture
%   was applied. The link resolver is not unregistered: registration is a
%   global setting of the session and is idempotent per IRI prefix, so the
%   resolver stays registered for whatever runs after the fixture.
%
%   This is the counterpart of ommtest.helper.ModelVersionFixture in
%   openMINDS_MATLAB, which is part of that repository's test tooling and
%   not of the packaged toolbox, with the version taken from the
%   preference instead of an argument.
%
%   Restoring the version does not undo everything a switch causes. Class
%   definitions are reloaded when the version changes, but only once no
%   instance of them is held in memory: an instance that outlives the
%   test, directly or in a singleton, pins the definition it was created
%   from. Leave no openMINDS instances behind and this fixture is enough.
%
%   Usage:
%       testCase.applyFixture(omkg.test.fixtures.KgOpenMindsVersionFixture());
%
%   See also matlab.unittest.fixtures.Fixture, openminds.version

    properties (SetAccess = immutable)
        % Model version the KG is pinned to, as "vX.Y"
        ModelVersion (1,1) string
    end

    methods
        function fixture = KgOpenMindsVersionFixture()
            % Resolved here rather than in setup so that isCompatible
            % compares a fixed version: a test may change the preference
            % while the fixture is applied, and a fixture built from
            % another pinned version must not stand in for this one.
            fixture.ModelVersion = sprintf("v%d.0", omkg.getpref("KgOpenMINDSVersion"));
        end

        function setup(fixture)
            previousVersion = openminds.version();

            if strcmp(previousVersion, fixture.ModelVersion)
                fixture.SetupDescription = sprintf(...
                    'openMINDS model version %s was already active.', fixture.ModelVersion);
            else
                % Registered before the version is changed, so that the
                % restore is on record from the moment there is something
                % to restore.
                fixture.addTeardown(@openminds.version, previousVersion);
                openminds.version(fixture.ModelVersion);

                fixture.SetupDescription = sprintf(...
                    'Selected openMINDS model version %s.', fixture.ModelVersion);
                fixture.TeardownDescription = sprintf(...
                    'Restored openMINDS model version %s.', previousVersion);
            end

            omkg.internal.checkEnvironment()
        end
    end

    methods (Access = protected)
        function tf = isCompatible(fixture, other)
        % isCompatible - Whether a shared fixture can stand in for another
        %
        %   Two fixtures selecting the same version have the same effect,
        %   so a shared one is kept rather than torn down and set up
        %   again. One naming another version is not interchangeable: its
        %   setup has to run for the version it names to be the active
        %   one.
            tf = fixture.ModelVersion == other.ModelVersion;
        end
    end
end
