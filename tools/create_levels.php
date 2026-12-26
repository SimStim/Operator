#!/usr/bin/env php
<?php
declare(strict_types=1);

/**
 * Create new unique Operator levels.
 *
 * Uses the existing Godot generation/solver pipeline (tools/generate_levels.gd)
 * to generate layouts and prove each candidate with the exact solver. It then
 * rejects candidates whose gameplay contentHash already exists and writes new
 * files as data/levels/level-XXXX.json.
 *
 * Usage:
 *   php tools/create_levels.php [count] [options]
 *
 * Options:
 *   --count=N            Number of new levels to create (default 1)
 *   --tier=TIER          Only use spec templates from one tier
 *                        (common|uncommon|rare|epic|legendary)
 *   --from-level=ID      Use the campaign spec matching this level id
 *   --specs=PATH         Spec templates file (default tools/campaign_specs.json)
 *   --seed=N             Starting seed (random when omitted)
 *   --attempts=N         Max seed attempts per level (default 20)
 *   --min-waiting-slots=N
 *                        Raise every candidate's waitingSlots to at least N
 *                        (template range: 10..30)
 *   --godot=PATH         Godot 4.8 binary (default $GODOT or auto-detect)
 *   --help               Show this help
 *
 * Run `php tools/index_levels.php` afterwards to distribute levels into
 * difficulty tiers and update pack manifests.
 */

const TIERS = ['common', 'uncommon', 'rare', 'epic', 'legendary'];
const TIER_DEFAULT_WAITING_SLOTS = [
    'common' => [10, 14],
    'uncommon' => [12, 18],
    'rare' => [16, 22],
    'epic' => [20, 26],
    'legendary' => [24, 30],
];

$root = dirname(__DIR__);
$levelsDir = $root . '/data/levels';

function usage(): void {
    fwrite(STDERR, <<<TXT
Usage: php tools/create_levels.php [count] [options]

Creates new unique levels using the existing Godot exact-solver pipeline,
checks for duplicate contentHash, and writes data/levels/level-XXXX.json.

Options:
  --count=N           Number of levels to create (default 1)
  --tier=TIER         Template tier filter (common|uncommon|rare|epic|legendary)
  --from-level=ID     Use the template spec for this level id
  --specs=PATH        Specs template file (default tools/campaign_specs.json)
  --seed=N            Starting seed (random when omitted)
  --attempts=N        Max attempts per level (default 20)
  --min-waiting-slots=N
                      Raise every candidate's waitingSlots to at least N
                      (template range: 10..30)
  --godot=PATH        Godot 4.8 binary (default \$GODOT or auto-detect)
  --help              Show this help

TXT);
    exit(1);
}

function parse_cli(array $argv): array {
    $opts = [
        'count' => null,
        'tier' => null,
        'from-level' => null,
        'specs' => null,
        'seed' => null,
        'attempts' => 20,
        'min-waiting-slots' => null,
        'godot' => null,
    ];
    $positional = [];
    for ($i = 1; $i < count($argv); $i++) {
        $arg = $argv[$i];
        if ($arg === '--help' || $arg === '-h') {
            usage();
        }
        if (str_starts_with($arg, '--')) {
            $body = substr($arg, 2);
            $eq = strpos($body, '=');
            if ($eq !== false) {
                $key = substr($body, 0, $eq);
                $value = substr($body, $eq + 1);
            } else {
                $key = $body;
                if (!array_key_exists($key, $opts)) {
                    fwrite(STDERR, "Unknown option: --$key\n");
                    usage();
                }
                $value = $argv[++$i] ?? '';
            }
            if (!array_key_exists($key, $opts)) {
                fwrite(STDERR, "Unknown option: --$key\n");
                usage();
            }
            $opts[$key] = $value;
        } else {
            $positional[] = $arg;
        }
    }
    if ($opts['count'] === null) {
        $opts['count'] = count($positional) > 0 ? (int)$positional[0] : 1;
    }
    $opts['count'] = max(1, (int)$opts['count']);
    $opts['attempts'] = max(1, (int)$opts['attempts']);
    if ($opts['tier'] !== null && !in_array($opts['tier'], TIERS, true)) {
        fwrite(STDERR, "Invalid --tier: {$opts['tier']}\n");
        usage();
    }
    if ($opts['min-waiting-slots'] !== null) {
        $rawMin = (string)$opts['min-waiting-slots'];
        if (preg_match('/^\d+$/', $rawMin) !== 1) {
            fwrite(STDERR, "Invalid --min-waiting-slots: {$rawMin}\n");
            usage();
        }
        $minWaiting = (int)$rawMin;
        if ($minWaiting < 10 || $minWaiting > 30) {
            fwrite(STDERR, "Invalid --min-waiting-slots: must be between 10 and 30 (template waiting-slot range)\n");
            usage();
        }
        $opts['min-waiting-slots'] = $minWaiting;
    }
    return $opts;
}

function find_godot(?string $explicit): string {
    $candidates = [];
    if ($explicit !== null && $explicit !== '') {
        $candidates[] = $explicit;
    }
    $env = getenv('GODOT');
    if ($env !== false && $env !== '') {
        $candidates[] = $env;
    }
    $candidates[] = '/tmp/opencode/godot/Godot_v4.8-stable_linux.x86_64';
    $candidates[] = 'godot';
    $candidates[] = 'godot4';
    foreach ($candidates as $candidate) {
        if (str_contains($candidate, '/')) {
            if (is_file($candidate) && is_executable($candidate)) {
                return $candidate;
            }
            continue;
        }
        $path = trim((string)shell_exec('command -v ' . escapeshellarg($candidate) . ' 2>/dev/null'));
        if ($path !== '') {
            return $path;
        }
    }
    fwrite(STDERR, "Godot 4.8 binary not found. Set GODOT=/path/to/godot or pass --godot=PATH.\n");
    exit(1);
}

function pretty_json_2(mixed $data): string {
    $json = json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    $json = preg_replace_callback('/^( +)/m', static function (array $m): string {
        return str_repeat(' ', intdiv(strlen($m[1]), 2));
    }, $json);
    return $json . "\n";
}

function remove_tree(string $dir): void {
    if (!is_dir($dir)) {
        return;
    }
    $entries = scandir($dir);
    if ($entries === false) {
        return;
    }
    foreach ($entries as $entry) {
        if ($entry === '.' || $entry === '..') {
            continue;
        }
        $path = $dir . '/' . $entry;
        if (is_dir($path)) {
            remove_tree($path);
        } else {
            @unlink($path);
        }
    }
    @rmdir($dir);
}

function content_hash(string $path): string {
    $text = file_get_contents($path);
    if ($text === false) {
        return '';
    }
    $data = json_decode($text, true);
    if (!is_array($data)) {
        return '';
    }
    $hash = $data['contentHash'] ?? '';
    return is_string($hash) ? $hash : '';
}

function next_level_number(string $levelsDir, array $extraNumbers): int {
    $max = 0;
    foreach (glob($levelsDir . '/level-*.json') ?: [] as $path) {
        if (preg_match('/level-(\d+)\.json$/', basename($path), $m)) {
            $max = max($max, (int)$m[1]);
        }
    }
    foreach ($extraNumbers as $n) {
        $max = max($max, (int)$n);
    }
    return $max + 1;
}

function run_generator(string $godot, string $root, string $specPath, string $outDir, int $maxSeeds): array {
    $cmd = [
        $godot,
        '--headless',
        '--path', $root,
        '--script', 'res://tools/generate_levels.gd',
        '--',
        '--specs', $specPath,
        '--out-dir', $outDir,
        '--write',
        '--max-seeds', (string)max(1, $maxSeeds),
    ];
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];
    $proc = proc_open($cmd, $descriptors, $pipes, $root);
    if (!is_resource($proc)) {
        return ['code' => 1, 'out' => '', 'err' => 'failed to start Godot'];
    }
    fclose($pipes[0]);
    $out = stream_get_contents($pipes[1]) ?: '';
    fclose($pipes[1]);
    $err = stream_get_contents($pipes[2]) ?: '';
    fclose($pipes[2]);
    $code = proc_close($proc);
    return ['code' => $code, 'out' => $out, 'err' => $err];
}

$opts = parse_cli($argv);
$godot = find_godot($opts['godot']);
$specsPath = $opts['specs'] !== null ? (string)$opts['specs'] : $root . '/tools/campaign_specs.json';
if (!str_starts_with($specsPath, '/')) {
    $specsPath = $root . '/' . $specsPath;
}
if (!is_file($specsPath)) {
    fwrite(STDERR, "Specs file not found: $specsPath\n");
    exit(1);
}
$specsDoc = json_decode((string)file_get_contents($specsPath), true, 512, JSON_THROW_ON_ERROR);
$specs = $specsDoc['levels'] ?? [];
if (!is_array($specs) || count($specs) === 0) {
    fwrite(STDERR, "No level specs found in $specsPath\n");
    exit(1);
}

$templates = array_values(array_filter($specs, static function (array $spec) use ($opts): bool {
    if ($opts['from-level'] !== null && (string)($spec['id'] ?? '') !== (string)$opts['from-level']) {
        return false;
    }
    if ($opts['tier'] !== null && (string)($spec['tier'] ?? '') !== (string)$opts['tier']) {
        return false;
    }
    return true;
}));
if (count($templates) === 0) {
    fwrite(STDERR, "No matching template specs found.\n");
    exit(1);
}

$existingHashes = [];
foreach (glob($levelsDir . '/*.json') ?: [] as $path) {
    $hash = content_hash($path);
    if ($hash !== '') {
        $existingHashes[$hash] = basename($path);
    }
}

$tmpRoot = sys_get_temp_dir() . '/operator-create-levels-' . getmypid();
remove_tree($tmpRoot);
mkdir($tmpRoot, 0775, true);
$createdNumbers = [];
$created = 0;
$failures = 0;
$seedBase = $opts['seed'] !== null ? (int)$opts['seed'] : null;
$attemptCounter = 0;

try {
    for ($n = 0; $n < $opts['count']; $n++) {
        $template = $templates[$n % count($templates)];
        $made = false;
        for ($attempt = 0; $attempt < $opts['attempts'] && !$made; $attempt++) {
            $attemptCounter++;
            if ($seedBase !== null) {
                $seed = $seedBase + $attemptCounter - 1;
            } else {
                $seed = random_int(1, 2000000000);
            }
            $tempId = sprintf('candidate-%d-%d-%d', getmypid(), $attemptCounter, $attempt);
            $spec = $template;
            if ($opts['min-waiting-slots'] !== null) {
                $tier = (string)($template['tier'] ?? 'uncommon');
                $currentWaiting = array_key_exists('waitingSlots', $template)
                    ? $template['waitingSlots']
                    : (TIER_DEFAULT_WAITING_SLOTS[$tier] ?? [10, 30]);
                $minWaiting = (int)$opts['min-waiting-slots'];
                if (is_array($currentWaiting)) {
                    $lo = (int)($currentWaiting[0] ?? $minWaiting);
                    $hi = (int)($currentWaiting[1] ?? $lo);
                    if ($hi < $lo) {
                        [$lo, $hi] = [$hi, $lo];
                    }
                    $spec['waitingSlots'] = [max($lo, $minWaiting), max($hi, $minWaiting)];
                } else {
                    $spec['waitingSlots'] = max((int)$currentWaiting, $minWaiting);
                }
            }
            $spec['id'] = $tempId;
            $spec['title'] = (string)($template['title'] ?? 'Generated Level') . ' (gen ' . $seed . ')';
            $spec['seed'] = $seed;
            $spec['max_seeds'] = 1;

            $attemptDir = $tmpRoot . '/attempt-' . $attemptCounter;
            $outDir = $attemptDir . '/out';
            mkdir($outDir, 0775, true);
            $specPath = $attemptDir . '/spec.json';
            file_put_contents($specPath, pretty_json_2(['schemaVersion' => 1, 'levels' => [$spec]]));

            $res = run_generator($godot, $root, $specPath, $outDir, 1);
            $candidatePath = $outDir . '/' . $tempId . '.json';
            if ($res['code'] !== 0 || !is_file($candidatePath)) {
                remove_tree($attemptDir);
                continue;
            }
            $text = (string)file_get_contents($candidatePath);
            $data = json_decode($text, true);
            remove_tree($attemptDir);
            if (!is_array($data)) {
                continue;
            }
            // The pipeline already ran the exact solver; verify the stored proof flag.
            if (!isset($data['solver']) || !is_array($data['solver']) || ($data['solver']['winnable'] ?? false) !== true) {
                continue;
            }
            $hash = (string)($data['contentHash'] ?? '');
            if ($hash === '') {
                continue;
            }
            if (isset($existingHashes[$hash])) {
                echo "SKIP duplicate {$existingHashes[$hash]} (seed $seed)\n";
                continue;
            }
            $nextNumber = next_level_number($levelsDir, $createdNumbers);
            $newId = sprintf('level-%04d', $nextNumber);
            $data['id'] = $newId;
            $data['title'] = sprintf('Level %04d', $nextNumber);
            $outPath = $levelsDir . '/' . $newId . '.json';
            if (file_exists($outPath)) {
                fwrite(STDERR, "Refusing to overwrite existing $outPath\n");
                $failures++;
                $made = true;
                break;
            }
            $encoded = json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
            $encoded = preg_replace_callback('/^( +)/m', static function (array $m): string {
                return str_repeat(' ', intdiv(strlen($m[1]), 2));
            }, $encoded) . "\n";
            file_put_contents($outPath, $encoded);
            $createdNumbers[] = $nextNumber;
            $existingHashes[$hash] = $newId;
            $metrics = $data['solver']['metrics'] ?? [];
            printf(
                "CREATED %s (seed %d, vehicles %d, reachable %d, losing %d, winning %d)\n",
                $outPath,
                $seed,
                count($data['vehicles'] ?? []),
                (int)($metrics['reachableStates'] ?? 0),
                (int)($metrics['losingStates'] ?? 0),
                (int)($metrics['winningStates'] ?? 0),
            );
            $created++;
            $made = true;
        }
        if (!$made) {
            fwrite(STDERR, "FAILED to create level {$n} after {$opts['attempts']} attempt(s)\n");
            $failures++;
        }
    }
} finally {
    remove_tree($tmpRoot);
}

echo "Created $created level(s), failures $failures.\n";
if ($created > 0) {
    echo "Run `php tools/index_levels.php` to redistribute tiers and update pack manifests.\n";
}
exit($failures === 0 ? 0 : 1);
