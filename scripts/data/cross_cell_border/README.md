#Cross cell border benchmark

A set of scripts to provide an automatic way to travel at high speed over multiple cells in the exterior world.
Use `"3,6"` as the start cell of an approximate center of the Morrowind default worldspace.
The player moves by a rectangular spiral with limit by simulation time.

Simple usage:
```bash
"${OPENMW_BINARY_DIR:?}/openmw" \
    --skip-menu \
    --no-grab \
    --start "3,6" \
    --script-run "${OPENMW_SOURCE_DIR:?}/scripts/data/cross_cell_border/setup.mwscript" \
    --data "${OPENMW_SOURCE_DIR:?}/scripts/data/cross_cell_border" \
    --content cross_cell_border.omwscripts
```
