Sandbox Examples
================

The ``Data Files`` bundle now ships with ``sandbox.omwscripts`` – an optional
collection of ready-to-run Lua scripts that exercise the new navigation hooks
and barter helpers added to the API.

Getting started
---------------

1. Add the sandbox scripts to your load order. In ``openmw.cfg`` either append
   ``data=<path-to-openmw>/data`` (if not already present) or register the
   module explicitly::

       content=sandbox.omwscripts

2. Launch the game. The sandbox package automatically attaches:

   - ``scripts/sandbox/navigation_listener.lua`` to NPCs/creatures – it listens
     for ``NavigationPathUpdate`` events and forwards compact summaries to the
     player.
   - ``scripts/sandbox/navigation_hud.lua`` to the player – it prints path
     updates to the console and HUD, showing waypoint counts and distances.
   - ``scripts/sandbox/trade_probe.lua`` to the player – it registers the
     console command ``sandboxprice`` which uses
     ``Actor.getBarterOffer`` to inspect merchant prices.

3. Open the console, click on a merchant, and run for example::

       sandboxprice 250 sell

   The command reports how much gold the selected actor will offer for a stack
   worth 250 gold and demonstrates the new economy helper.

The navigation listener will emit live messages any time an actor receives a
path update (e.g. when guards pursue the player), making it easy to observe the
data provided by ``Actor.getNavigationState`` and the
``AI.registerNavigationListener`` callback.
