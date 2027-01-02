# #3742: a loft with a negative `signedVolume` is folded, not facing inward

The Booleans cookbook recipe "trust a loft result before cutting with it" took
`orientedForward()` of the loft and then required `isSelfIntersecting() == false`. That accepts a
loft whose wall lies on itself. The recipe now refuses a negative `signedVolume` instead of turning
it, and says that passing both tests proves nothing.

## Why a negative loft is not an inward-facing solid

`BRepOffsetAPI_ThruSections` builds its solid, classifies the point at infinity against it with
`BRepClass3d_SolidClassifier::PerformInfinitePoint`, and rebuilds the solid on the reversed shell
when that point reads `TopAbs_IN`. All three places it makes a solid do this
(`BRepOffsetAPI_ThruSections.cxx`, read in the `V8_0_1` tree; the issue records the same on OCCT's
`IR` and `master` branches). So the kernel has already turned a loft that faced inward, which the
first two rows below show: the same cylinder built from the top down and from the bottom up reads
the same positive volume.

## Measured, on the pinned kernel (`kernel-8.0.2-c4`)

The program below, against a debug build of this package, 2027-01-02. Every loft is a cylinder of
radius 2 through circles at the heights given, `solid: true, ruled: false`.

| heights | `isValidSolid` | `signedVolume` | `isSelfIntersecting()` | recipe before | recipe now |
|---|---|---|---|---|---|
| 0, 5, 10 | true | 125.66370442158701 | false | accepts | accepts |
| 10, 5, 0 | true | 125.66370442158701 | false | accepts | accepts |
| 0, 10, 5 | true | -62.831852210793485 | false | **accepts** | refuses |
| 0, 10, 8 | true | -100.5309635372696 | false | **accepts** | refuses |
| 0, 10, -5 | true | -62.83185221079343 | false | **accepts** | refuses |
| 0, 10, 5, 20 | true | 251.32740884317388 | false | **accepts** | **accepts** |

The last row is the limit of the recipe. The wall goes up to 10, back to 5 and on to 20, so it is
folded like the others, and it ends above where it started, so its volume is positive. Neither test
reports it. Used as the tool of a subtraction from a 10 x 10 x 3 box spanning z = 6 to 9:

```
box 299.99999999999994 | cut 299.9996821808712 | isValid true | removed 0.00031781912872475004 | a sound cylinder removes 37.69911184307752
```

Why `isSelfIntersecting()` reads `false` for a fold is #3675 (`Scripts/repro/3675/`).

## What this does not show

That every loft with a negative `signedVolume` crosses itself. The kernel's own reversal is read
from source; the rest is these cases and the random lofts of circles and squares the issue
describes. The docs say "in every case measured" for that reason.

## The program

Built against the package's own module and objects, with the module and link flags
`Scripts/check-doc-snippets.py` derives (`toolchain_args`, `link_args`) plus the pinned kernel
archive from `.build/artifacts`.

```swift
import OCCTSwift

func circle(_ z: Double) -> Wire {
    Wire.circle(origin: SIMD3(0, 0, z), normal: SIMD3(0, 0, 1), radius: 2)!
}

// The recipe as it stood, and as it stands now. Each returns the solid it would let a boolean use.
func oldRecipe(_ sections: [Wire]) -> Shape? {
    guard let raw = Shape.loft(profiles: sections, solid: true, ruled: false),
          let solid = raw.orientedForward(),
          solid.isSelfIntersecting() == false
    else { return nil }
    return solid
}
func newRecipe(_ sections: [Wire]) -> Shape? {
    guard let solid = Shape.loft(profiles: sections, solid: true, ruled: false),
          solid.signedVolume > 0,
          solid.isSelfIntersecting() == false
    else { return nil }
    return solid
}

for (name, zs) in [("up 0,5,10", [0.0, 5, 10]), ("down 10,5,0", [10.0, 5, 0]),
                   ("fold 0,10,5", [0.0, 10, 5]), ("fold 0,10,8", [0.0, 10, 8]),
                   ("fold 0,10,-5", [0.0, 10, -5]), ("fold 0,10,5,20", [0.0, 10, 5, 20])] {
    let sections = zs.map(circle)
    let raw = Shape.loft(profiles: sections, solid: true, ruled: false)!
    print(name, "| isValidSolid", raw.isValidSolid, "| signedVolume", raw.signedVolume,
          "| isSelfIntersecting", String(describing: raw.isSelfIntersecting()),
          "| old recipe", oldRecipe(sections) == nil ? "refuses" : "accepts",
          "| new recipe", newRecipe(sections) == nil ? "refuses" : "accepts")
}

// The fold neither test catches, used as a tool. The box spans z = 6 to 9, inside the fold.
let folded = newRecipe([0.0, 10, 5, 20].map(circle))!
let box = Shape.box(origin: SIMD3(-5, -5, 6), width: 10, height: 10, depth: 3)!
let cut = box.subtracting(folded)!
print("box", box.volume!, "| cut", cut.volume!, "| isValid", cut.isValid,
      "| removed", box.volume! - cut.volume!, "| a sound cylinder removes", Double.pi * 4 * 3)
```
