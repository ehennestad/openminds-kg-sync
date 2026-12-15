function [isPinned, pinnedVersionStr, activeVersionStr] = isPinnedOpenMindsVersionActive()
% isPinnedOpenMindsVersionActive - Whether the active openMINDS version is the pinned one
%
% Syntax:
%   [isPinned, pinnedVersionStr, activeVersionStr] = ...
%       omkg.internal.isPinnedOpenMindsVersionActive()
%
% Output Arguments:
%   isPinned         - True if openminds.version() is the version given by
%                      the KgOpenMINDSVersion preference
%   pinnedVersionStr - The pinned version, e.g. "v4.0"
%   activeVersionStr - The active version, as openminds.version() gives it
%
%   The KG does not expose which openMINDS schema version it serves (and
%   may run mixed versions across spaces), so the expected version is a
%   pinned preference rather than something detected at runtime.

    pinnedVersionStr = sprintf("v%d.0", omkg.getpref("KgOpenMINDSVersion"));
    activeVersionStr = openminds.version();
    isPinned = strcmp(activeVersionStr, pinnedVersionStr);
end
