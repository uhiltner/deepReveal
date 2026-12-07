---
name: Bug report
about: Report a wrong result, an error or a misleading help page
title: "[Bug] "
labels: bug
---

Before you report: please check the "Known issues" section of `NEWS.md`.
Your problem may already be listed there, with the version that fixes it.

**What happened**

A short description of the problem.

**Minimal reproducible example**

The smallest code that shows the problem, ideally with the bundled example
data (`deepReveal_example_data`) or a few numbers typed in by hand. If
possible, run it with the `reprex` package and paste the output.

```r
library(deepReveal)

```

**Expected result**

What you expected, and why (for example a value computed by hand, or the
help page text).

**Actual result**

What you got: the value, error or warning message, copied as text.

**Versions**

- deepReveal version (`packageVersion("deepReveal")`):
- R version (`R.version.string`):
- Operating system:
- Only for permutation importance, feature value sensitivity or training
  (Keras functions): keras3 or keras version, TensorFlow version
  (`tensorflow::tf_version()`)

<details>
<summary>sessionInfo()</summary>

```r
# paste the output of sessionInfo() here
```

</details>
