# #3681: an L-shaped polygon and a circle cannot be joined

Measured on the pinned kernel (V8_0_2 plus the carried patches) with `probe.mm`; the output is in
`probe-output.txt`. The logic of `BRepFill_CompatibleWires.cxx` is the same on upstream `master`
and `IR` as of 2026-12-23 (the only difference in the file is a licence comment).

## Cause

A kernel limitation in `BRepFill_CompatibleWires::SameNumberByPolarMethod`, reached by
`BRepOffsetAPI_ThruSections` (`CheckCompatibility`, on by default) and by
`BRepOffsetAPI_MakePipeShell` whenever the sections have different numbers of edges.

The method carries each vertex of one section to the other along the ray from the section's centroid
of length. That assumes each vertex lies in its own direction. The L in the issue is symmetric, and
its outer corner and its reflex corner are both at -135 degrees from that centroid, so both land on
one point of the circle. The sections then end with different edge counts, and the method sets
`BRepFill_ThruSectionErrorStatus_Failed`. With the circle first the status is
`ProfilesInconsistent`.

Controls in the probe: an L with unequal arms, and a symmetric L with thicker arms, have all six
vertices in distinct directions and loft to valid solids. Moving the circle does not help, since the
rays come from the L's own centroid.

## What does not work

`CheckCompatibility(false)` reports `IsDone` and returns a solid that `BRepCheck_Analyzer` calls
invalid. OCCTSwift keeps the check on.

## Workaround for a caller

Give both sections the same number of edges: the circle as six arcs matched to the L's six sides
lofts to a valid solid, because equal counts go to `ComputeOrigin` instead of the polar method.

## Not done here

No carried patch and no upstream report. Both need a person's decision.
