## Topic
Python list aliasing and shallow copies

## Target level
4/5 per subskill, followed by a mixed assessment.

## Skill map
Assignment and aliasing  [████████░░] 4/5
Mutation and rebinding   [████████░░] 4/5
Shallow outer copies     [████████░░] 4/5
Shared nested lists      [████████░░] 4/5

## Evidence
- Assignment and aliasing. On the first two predictions, identified that assignment binds both names to the same list and that rebinding one name leaves the other on the original. Both unprompted.
- Mutation and rebinding. Correctly predicted the effect of append through an alias and contrasted it with addition and rebinding in a separate snippet. Both unprompted.
- Shallow outer copies. Correctly predicted that appending to the outer list from copy() and replacing a slot in a sliced copy leave the original outer list unaffected. Both unprompted.
- Shared nested lists. Correctly traced inner mutation through the shared elements of copy() and slicing in separate snippets. Both unprompted.

## Current focus
Session closed at the captain’s request after the first mixed-assessment question. All four skills remain at 4/5. The mixed assessment is incomplete.

## Due for review
No weakest skill was identified by the evidence. Slice assignment versus rebinding, shallow outer copies, shared nested lists, and the integrative problem remain to be checked in the mixed assessment.

## Mixed assessment
1. Passed independently. For update(items) with items.append(3) followed by items = [], predicted [1, 2, 3] [] and explained the shared mutation, local rebinding, and returned list.

## Unanswered assessment question

```python
a = [1, 2]
b = a
b[:] = [7, 8]
b = [9]
print(a, b)
```

What does this print, and how do the two assignments involving b differ in what they change?
