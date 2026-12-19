// Markdown a model really writes, one sample per construct, shared by the
// rendering tests and the goldens.

/// A real LaTeX reply (inline maths, a currency sentence that
/// must stay prose, and a multi-line display block).
const mathReply = r'''
Mass-energy equation $E = mc^2$ is written on one line, and so is the fraction $\frac{a+b}{c}$.

- Sum: $\sum_{i=1}^{n} i = \frac{n(n+1)}{2}$
- Gaussian integral: $\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}$
- Greek letters: $\alpha\beta\gamma \to \infty$

Inverse of a 2x2 matrix:

$$
\begin{pmatrix} a & b \\ c & d \end{pmatrix}^{-1} = \frac{1}{ad-bc}\begin{pmatrix} d & -b \\ -c & a \end{pmatrix}
$$

Parenthesized notation works too: \(x^2 + y^2 = r^2\), and

\[
\oint_C \mathbf{F}\cdot d\mathbf{r} = \iint_S (\nabla \times \mathbf{F}) \cdot d\mathbf{S}
\]

Lunch comes in $5 and $10 tiers, neither of which is a formula; `$HOME` in code isn't either.''';

/// Headings, paragraphs and mixed CJK / Latin text.
const headingsReply = '''
# Heading 1
Body paragraph: KH Go (KH Go) brings the model, tools and workspace together; with **bold**, *italic*, ~~strikethrough~~ and `inline code` mixed in, the line height doesn't jump.

## Heading 2
Chinese and English mixed together; full-width punctuation "quotes", (parentheses), ——em dashes...... should not be squeezed.

### Heading 3
#### Heading 4
##### Heading 5
###### Heading 6
Last paragraph.''';

/// Lists: nested, ordered, task lists.
const listsReply = '''
1. Step one: install dependencies
2. Step two: run the tests
   - Unit tests
   - Component tests
     1. Light
     2. Dark
3. Step three: commit

- An unordered item whose text is long enough to wrap: the second line should line up with the text of the first line, not with the bullet
- [ ] To do: tidy the data
- [x] Done: fix shipped

9. Step nine
10. Step ten: two-digit numbers show in full
11. Step eleven''';

/// Blockquotes and GitHub alerts.
const quotesReply = '''
> A quote.
>
> > A nested quote.

> [!NOTE]
> This is a note.

> [!TIP]
> Regenerate the screenshots with `flutter test --update-goldens`.

> [!IMPORTANT]
> Run the full test suite before releasing.

> [!WARNING]
> This operation overwrites local changes.

> [!CAUTION]
> Deletion cannot be undone.''';

/// A table with alignment and inline Markdown in cells.
const tableReply = '''
| Model | Context | Price (yuan / million tokens) | Notes |
|:---|:---:|---:|---|
| DeepSeek-V4-Pro | 128K | 4.00 | **Default**, stronger reasoning |
| DeepSeek-V41-Flash | 64K | 1.00 | Faster, `cheaper` |
| Custom | — | — | See [docs](https://example.com) |''';

/// Code: a fenced block, a diff, and a Mermaid chart.
const codeReply = '''
```dart
void main() {
  final greeting = 'Hello, KH Go!'; // a very long comment to check that horizontal scrolling works normally without stretching the whole page wide
  print(greeting);
}
```

```diff
@@ -1,3 +1,3 @@
 import 'a.dart';
-final retries = 3;
+final retries = 1;
```

```mermaid
graph TD
  A[User] --> B{KH Go}
  B --> C[Model]
```''';

/// Rules, footnotes, HTML bits, "Key: value" lines, long words.
const miscReply = '''
Status: Running
Version: 0.2.1

---

Footnote reference[^1], superscript x<sup>2</sup>, subscript H<sub>2</sub>O, shortcut <kbd>Ctrl</kbd>+<kbd>C</kbd>, <u>underline</u>, <mark>highlight</mark>.<br>After the line break.

<details>
<summary>Expand details</summary>

Collapsed content.

</details>

Very long link https://example.com/a/very/long/path/that/keeps/going/and/going/without/any/spaces/at/all?query=1 and the very long word Pneumonoultramicroscopicsilicovolcanoconiosis both need to wrap. Emoji 🎉👍

[^1]: This is the footnote content.''';
