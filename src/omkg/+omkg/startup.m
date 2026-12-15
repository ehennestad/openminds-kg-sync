% The environment check needs no login, and the EBRAINS login is
% interactive, so a version mismatch is reported before the user is asked
% to log in.
omkg.internal.checkEnvironment();

ebrains.authenticate()

fprintf("Default server: %s\n", omkg.getpref('DefaultServer'))
fprintf("Default space: %s\n", omkg.getpref('DefaultSpace'))
