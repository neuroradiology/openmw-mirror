####################
OpenMW Game Template
####################

OpenMW Game Template, or simply, the Template, is a set of base assets required
for OpenMW to run. These include ``template.omwgame`` along with models, textures,
fonts, and UI content. The Template can be used as a foundation for a standalone
game in OpenMW, without requiring any of the original, copyrighted Morrowind assets.
With the exception of ``Pelagiad.ttf`` font file, the Template is released as
`public domain <https://creativecommons.org/publicdomain/zero/1.0/>`_.


Installation
************

Download a fresh copy of OpenMW
===============================

Get the `latest release <https://github.com/OpenMW/openmw/releases/latest>`_
for your operating system.


Download the Template (Example Suite)
=====================================

The Template is installed the same way you would install a mod, with general
instructions available at :doc:`mod-install`. It can be downloaded from
`its repository <https://gitlab.com/OpenMW/example-suite/-/archive/master/example-suite-master.zip>`_
and requires OpenMW 0.47 or later.

Extract the zip archive on your disk. We'll use C:/example-suite-master as
the extracted path for the rest of this page, but you can put it anywhere.

.. note::

    It's adviseable to not put the Template files in the same folder as your
    Morrowind files. This is especially valid when you don't wish to mix the two games
    and use the Template as a foundation for a standalone game.


Run the game
************

After the installation, create a shortcut (or alias) for OpenMW and make sure the Template data is used::

	# Windows
        openmw.exe --replace=config --config C:/example-suite-master --user-data C:/example-suite-master

        # Linux / macOS
        openmw --replace=config --config /path/to/example-suite-master --user-data /path/to/example-suite-master

Then, run the game and enjoy an empty island. It is not empty though! It is
full of potential to start making your very own game on the OpenMW engine. Good luck! 
