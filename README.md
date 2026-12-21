# PHP 7.4.33 + PHP2Shell patch (Windows build check)

Builds PHP 7.4.33 (NTS, VC15) for Windows with the official minimal backport for
CVE-2026-109618 / CVE-2026-109619 (php-src branch `PHP-7.4-CVE-2026-109618-109619`, commit 712e60f9),
using the official `php/php-windows-builder` (PGO training disabled).

The workflow also:
- checks that the PHP 7.4 (vc15) dependency packages can still be downloaded,
- runs smoke tests with php-cgi (request, file upload, memory-limit behavior),
- tries to load the official SQL Server / WinCache extension DLLs for PHP 7.4,
- runs the Zend / tests / ext/session test suites,
- publishes small result files to the `results` branch,
- builds an unpatched 7.4.33 (x64) for comparison.

Run it from the Actions tab ("Run workflow") or by pushing to `main`.
