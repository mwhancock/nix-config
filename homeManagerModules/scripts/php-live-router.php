<?php
/**
 * php-live router for PHP's built-in server.
 *
 * Serves a docroot, executes PHP, and injects a tiny polling client so an
 * open browser tab reloads itself whenever a file under the docroot changes.
 *
 * PHP_LIVE_ROOT (set by the php-live wrapper) is the docroot. Everything
 * else is derived from the request.
 */

declare(strict_types=1);

$root = getenv('PHP_LIVE_ROOT');
if ($root === false || $root === '') {
    $root = getcwd();
}
$rootReal = realpath($root) ?: rtrim($root, '/');

$uri = urldecode(parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/');

/* ---------------------------------------------------- reload endpoint -- */
if ($uri === '/__php_live_version') {
    header('Content-Type: application/json');
    header('Cache-Control: no-store');
    echo json_encode(['v' => php_live_version($rootReal)]);
    return true;
}

/* ------------------------------------------------------- resolve path --- */
$candidate = $rootReal . $uri;
if (is_dir($candidate)) {
    $candidate = rtrim($candidate, '/') . '/index.php';
}

$path = realpath($candidate);

/* Refuse anything outside the docroot, and anything that is not a file. */
$inside = $path !== false
    && ($path === $rootReal || str_starts_with($path, $rootReal . DIRECTORY_SEPARATOR));

if (!$inside || !is_file($path)) {
    http_response_code(404);
    header('Content-Type: text/plain; charset=utf-8');
    echo "404 Not Found: {$uri}\n";
    return true;
}

/* Static assets: let the built-in server serve them (it sets the type). */
if (strtolower(pathinfo($path, PATHINFO_EXTENSION)) !== 'php') {
    return false;
}

/* --------------------------------------- execute PHP + inject reloader -- */
header('Cache-Control: no-store, must-revalidate');

$_SERVER['SCRIPT_FILENAME'] = $path;
$_SERVER['SCRIPT_NAME']     = $uri;
$_SERVER['PHP_SELF']        = $uri;

$cwd = getcwd();
chdir(dirname($path));

ob_start();
try {
    include $path;
} finally {
    $body = ob_get_clean();
    chdir($cwd);
}

$status = http_response_code();

/* Redirects and other non-body responses pass through untouched. */
if ($status >= 300 && $status < 400) {
    echo $body;
    return true;
}

$contentType = '';
foreach (headers_list() as $header) {
    if (stripos($header, 'Content-Type:') === 0) {
        $contentType = strtolower(trim(substr($header, 13)));
    }
}

$lower = strtolower($body);
$looksHtml = str_contains($lower, '<html')
    || str_contains($lower, '<body')
    || str_contains($lower, '</body>');

if ($looksHtml && ($contentType === '' || str_contains($contentType, 'text/html'))) {
    $body = php_live_inject($body);
}

echo $body;
return true;

/* ------------------------------------------------------------- helpers -- */
function php_live_version(string $root): string
{
    $entries = [];

    if (is_dir($root)) {
        $it = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS),
            RecursiveIteratorIterator::LEAVES_ONLY
        );
        foreach ($it as $file) {
            if ($file->isFile()) {
                $entries[$file->getPathname()] = $file->getMTime() . ':' . $file->getSize();
            }
        }
    }

    ksort($entries);

    return md5(implode('|', $entries));
}

function php_live_inject(string $html): string
{
    $script = php_live_script();
    $pos = stripos($html, '</body>');

    if ($pos !== false) {
        return substr($html, 0, $pos) . $script . substr($html, $pos);
    }

    return $html . $script;
}

function php_live_script(): string
{
    return <<<'HTML'
<script data-php-live>
(function () {
  var last = null;
  function poll() {
    fetch('/__php_live_version', { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (d) {
        if (last !== null && d.v !== last) { location.reload(); return; }
        last = d.v;
      })
      .catch(function () {});
  }
  setInterval(poll, 600);
  poll();
})();
</script>
HTML;
}
