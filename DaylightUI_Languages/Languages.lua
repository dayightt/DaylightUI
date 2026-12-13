-- The language files are the core's own (listed from its folder in this
-- .toc) and hand their lines to the namespace they are given, which here is
-- this addon's. Pointing it at the core's AddLanguage registers them there.
local _, ns = ...
ns.AddLanguage = DaylightUI.AddLanguage
