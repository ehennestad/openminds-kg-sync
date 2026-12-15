function checkEnvironment()
% checkEnvironment - Check that the session can run KG sync operations
%
%   Errors if the active openMINDS_MATLAB model version is not the one the
%   Knowledge Graph is pinned to (the KgOpenMINDSVersion preference). It
%   does not change the version: the version is a global setting of the
%   host session, and MATLAB does not reload class definitions while
%   instances of them exist, so the user switches it after clearing any
%   openMINDS instances.

    pinnedVersion = omkg.getpref("KgOpenMINDSVersion");
    [isPinned, expectedVersionStr, currentVersionStr] = ...
        omkg.internal.isPinnedOpenMindsVersionActive();
    if ~isPinned
        error("OMKG:checkEnvironment:OpenMindsVersionMismatch", ...
            ['The Knowledge Graph is pinned to openMINDS %s (preference ', ...
            '"KgOpenMINDSVersion"), but openMINDS_MATLAB is on %s. Clear ', ...
            'any openMINDS instances from memory (e.g. clear the variables ', ...
            'holding them, or "clear classes"), then run ', ...
            'openminds.version(%d) to switch: MATLAB does not reload class ', ...
            'definitions while instances of the previous version exist.'], ...
            expectedVersionStr, currentVersionStr, pinnedVersion)
    end

    % Ensure a KG resolver is registered in openminds' link resolver
    % registry. Registration is idempotent per IRI prefix, so a resolver
    % that was registered earlier (possibly reconfigured) is kept.
    openminds.registerLinkResolver( omkg.internal.KGResolver() )
end
