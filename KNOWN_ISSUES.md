
# List of known issues with the mod, might not be fixable

The mod isn't perfect and not everything cannot be done withot Heavy refactor, LUA mod changes or ReVolt changes in general.

## No Mirrored/Reveresd track support in the CUP.

What: 
Such tracks while can be selected, they're not load when actual stage is loading.
Proper monit with info is shown.

Reason:
Force load a mapi with singleplayer/splitscreen mode in LUA MOD doesn't have proper flags to set these mods (unless they're are and I'm dumb)

Potential Solution:
LUA mod change to add support for these bool flags while forcing track load in specific mode.


## Menu potential softlocks

What: 
In some rare occasions, mostly in custom menus, gmae might softlock.

Reason:
To my knowledge, some critical timings related to menu switch might cause issues. This is especially possible on custom frontends, as they have different camera transitions which impacts these transitons.

Potential Solution:
Tune code to minimalize the issue, don't know how to prevent it completely.


## Menu looks worse/no levels and other images

What:
Mod GUI font is different compared to revolt and screenshots.
Level images are not visible while selecting levels.

Reason:
The mod is adjusted for default ReVolt instalation. In that case, the "gfx" directory is right next to the exe file.
In some instalations (most likely with RV launcher) these files might be in different location which might cause issues. 

Potential solution:
On your end, just copy "gfx" directry with all game and levels graphic next to the RVGL.exe.

TODO: Add all posible paths as alternatives to search before fallback. 


## Track names with space in name doesn't work

What:
Track with spaces saves incorrectly

Reason: 
That's not supported by original RVGL, sorry

Potential soliution:
Fixed in custom cup format, as it supports names with spaces
Orginal cup format needs simply ommit these tracks, or later, in cup customizaiton fix them manually every time


## Custom Cup mod doesn't work with XMenu

Note: Should be Fixed since v1.0.9! TODO test

What:
While using https://www.revoltworld.net/dl/xmenu-rvgl/ Custom cup doesn't work! 
While menu LUA changes seems to work fine, when cup/race starts, all custom settings are ignored and most likely replaced with revolt defaults.

Reason:
Most likely it forces per race XMenu changes ignoring all LUA changes.
This is how XMenu works, cannot do anything in that from the mod perspective. 

Potential solution:
Fix is needed in XMenu to read LUA functions/config in the race as well. 
As a workaround (for e.g. any Chaos mod) - LUA SMenu works fine. https://www.revoltworld.net/dl/smenu-rvgl/



## Post-race car slowness is a bit wierd

What:
After race is finished and custom standings shows, cars are driving slowly (no pausse or completely stop)

Reason:
Workaround for issues while trying to add game pause or full car stop.
Disable AI breaks split-screen, and rest of the methods looks clunky without direct lua functions for full stop or something.

Potential solution:
Already done car slowness, maybe future refactor will make it better.
Alternative - LUA finctions update for game/physics pause.


## YES/NO quesion before going to the podium

What:
After final track is finished and Cup ends, the YES/NO monit with "Start the podium" is visible. 

Reason:
This is a workaround for broken LUA "ml.quit_race()" ("back to the menu" function). 
While it mostly works fine, it corrupts visivboxes for the menu. It's not an issue in the original menu as it doesn't have Visiboxes. But on cutom menus, map can be corrupted.

Workaround:
Reused original pause "quit" function with Yes/No monit which cannot be easy bypassed.
This is done only for custom frontends.


## CUP deletion is very limited.

What:
Cup management is limited, and deleting the CUP 
1. Works only for tracks from "mods" directotry (original "cups" don't work at all)
2. Even modded ones, are removed by modifying the contennt, as the file itself cannot be modded/replaced

Reason:
Cup management from LUA is very limited, due to restrictions what can be modified, and fact that nothing can be deleted.

Workaround:
Possible only to delete cupts from "mods" dir.
Also they are not acutally deleted, they are replaced with files which game knows to ignore, and there are the list
This might cause a lot of garbage in the cups dir, so there is additional information which file should be deleted.
Alternative - included Bash and Sh script for the semi-automatic cleanup