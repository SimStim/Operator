#!/usr/bin/env php
<?php
declare(strict_types=1);

/**
 * Index all existing levels and redistribute them across the five difficulty
 * tiers by scoring difficulty (baseScore = 1000 + 1000 * losing / winning).
 *
 * Levels are sorted easiest -> hardest, split into five balanced quantile
 * buckets (common/uncommon/rare/epic/legendary), renumbered sequentially as
 * level-0001.json ..., and pack manifests + campaign specs are updated.
 *
 * Pre-release utility: renumbering changes level IDs, so existing local save
 * records keyed by old level IDs will no longer match.
 *
 * Usage:
 *   php tools/index_levels.php [--dry-run]
 */

const TIERS = ['common', 'uncommon', 'rare', 'epic', 'legendary'];
const TIER_WAITING_SLOT_RANGES = [
    'common' => [10, 14],
    'uncommon' => [12, 18],
    'rare' => [16, 22],
    'epic' => [20, 26],
    'legendary' => [24, 30],
];

$root = dirname(__DIR__);
$levelsDir = $root . '/data/levels';
$specsPath = $root . '/tools/campaign_specs.json';
$packPaths = [
    $root . '/data/packs/free.json',
    $root . '/data/packs/paid.json',
];

$dryRun = in_array('--dry-run', $argv, true);
if (in_array('--help', $argv, true) || in_array('-h', $argv, true)) {
    fwrite(STDERR, "Usage: php tools/index_levels.php [--dry-run]\n");
    exit(0);
}

function pretty_json_2(mixed $data): string {
    $json = json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    $json = preg_replace_callback('/^( +)/m', static function (array $m): string {
        return str_repeat(' ', intdiv(strlen($m[1]), 2));
    }, $json);
    return $json . "\n";
}

function base_score(array $metrics): int {
    $winning = max(1, (int)($metrics['winningStates'] ?? 0));
    $losing = max(0, (int)($metrics['losingStates'] ?? 0));
    return 1000 + intdiv(2000 * $losing + $winning, 2 * $winning);
}

$files = glob($levelsDir . '/*.json') ?: [];
if (count($files) === 0) {
    fwrite(STDERR, "No level files found in $levelsDir\n");
    exit(1);
}

$levels = [];
foreach ($files as $path) {
    $text = (string)file_get_contents($path);
    $data = json_decode($text, true, 512, JSON_THROW_ON_ERROR);
    if (!is_array($data)) {
        fwrite(STDERR, "Invalid level JSON: $path\n");
        exit(1);
    }
    if (!isset($data['solver']) || !is_array($data['solver']) || ($data['solver']['winnable'] ?? false) !== true) {
        fwrite(STDERR, "Level is not solver-verified/winnable: $path\n");
        exit(1);
    }
    $metrics = $data['solver']['metrics'] ?? [];
    if (!is_array($metrics)) {
        $metrics = [];
    }
    $oldId = (string)($data['id'] ?? '');
    $oldTier = (string)($data['tier'] ?? '');
    if ($oldId === '') {
        fwrite(STDERR, "Level has no id: $path\n");
        exit(1);
    }
    $levels[] = [
        'path' => $path,
        'text' => $text,
        'oldId' => $oldId,
        'oldTier' => $oldTier,
        'baseScore' => base_score($metrics),
        'reachable' => (int)($metrics['reachableStates'] ?? 0),
        'losing' => (int)($metrics['losingStates'] ?? 0),
        'winning' => (int)($metrics['winningStates'] ?? 0),
    ];
}

usort($levels, static function (array $a, array $b): int {
    return [$a['baseScore'], $a['reachable'], $a['losing'], $a['oldId']]
        <=> [$b['baseScore'], $b['reachable'], $b['losing'], $b['oldId']];
});

$n = count($levels);
$tierCount = count(TIERS);
$oldToNew = [];
$tierCounts = array_fill_keys(TIERS, 0);
foreach ($levels as $i => &$level) {
    $tierIndex = intdiv($i * $tierCount, $n);
    $newTier = TIERS[$tierIndex];
    $newId = sprintf('level-%04d', $i + 1);
    $level['newId'] = $newId;
    $level['newTier'] = $newTier;
    $tierCounts[$newTier]++;
    $oldToNew[$level['oldId']] = [
        'newId' => $newId,
        'newTier' => $newTier,
    ];
}
unset($level);

foreach ($levels as $level) {
    printf(
        "%-12s -> %-10s %-10s -> %-9s base=%-5d reach=%-5d lose=%-5d win=%-5d\n",
        $level['oldId'],
        $level['newId'],
        $level['oldTier'],
        $level['newTier'],
        $level['baseScore'],
        $level['reachable'],
        $level['losing'],
        $level['winning'],
    );
}
echo "Distribution:";
foreach (TIERS as $tier) {
    echo " $tier={$tierCounts[$tier]}";
}
echo "\n";

if ($dryRun) {
    echo "Dry run: no files changed.\n";
    exit(0);
}

// Stage old files under non-.json names so renumbering cannot collide.
$staged = [];
foreach ($levels as $i => &$level) {
    $tmpPath = $level['path'] . '.indexing.' . getmypid() . '.' . $i . '.tmp';
    if (!rename($level['path'], $tmpPath)) {
        fwrite(STDERR, "Failed to stage {$level['path']}\n");
        exit(1);
    }
    $level['stagedPath'] = $tmpPath;
    $staged[] = $tmpPath;
}
unset($level);

try {
    foreach ($levels as $level) {
        $newText = preg_replace(
            '/^(\s*"id"\s*:\s*)"[^"]*"/m',
            '$1"' . $level['newId'] . '"',
            $level['text'],
            1
        );
        $newText = preg_replace(
            '/^(\s*"tier"\s*:\s*)"[^"]*"/m',
            '$1"' . $level['newTier'] . '"',
            (string)$newText,
            1
        );
        if (!is_string($newText) || !str_contains($newText, '"id": "' . $level['newId'] . '"')) {
            throw new RuntimeException('Failed updating id/tier in ' . $level['oldId']);
        }
        $dest = $levelsDir . '/' . $level['newId'] . '.json';
        if (file_put_contents($dest, $newText) === false) {
            throw new RuntimeException('Failed writing ' . $dest);
        }
    }
} catch (Throwable $e) {
    fwrite(STDERR, $e->getMessage() . "\n");
    // Best-effort rollback.
    foreach ($levels as $level) {
        $dest = $levelsDir . '/' . $level['newId'] . '.json';
        if (is_file($dest)) {
            @unlink($dest);
        }
    }
    foreach ($levels as $level) {
        if (isset($level['stagedPath']) && is_file($level['stagedPath'])) {
            @rename($level['stagedPath'], $level['path']);
        }
    }
    exit(1);
}

foreach ($staged as $tmpPath) {
    @unlink($tmpPath);
}

// Update pack manifests: keep each pack's covered levels in the new index order.
foreach ($packPaths as $packPath) {
    if (!is_file($packPath)) {
        continue;
    }
    $pack = json_decode((string)file_get_contents($packPath), true, 512, JSON_THROW_ON_ERROR);
    if (!is_array($pack) || !isset($pack['levels']) || !is_array($pack['levels'])) {
        continue;
    }
    $coveredOld = array_fill_keys(array_map('strval', $pack['levels']), true);
    $newLevels = [];
    foreach ($levels as $level) {
        if (isset($coveredOld[$level['oldId']]) || isset($coveredOld[$level['newId']])) {
            $newLevels[] = $level['newId'];
        }
    }
    $pack['levels'] = $newLevels;
    file_put_contents($packPath, pretty_json_2($pack));
}

// Keep campaign spec pointers aligned with the renumbered level ids/tiers.
if (is_file($specsPath)) {
    $specsDoc = json_decode((string)file_get_contents($specsPath), true, 512, JSON_THROW_ON_ERROR);
    if (is_array($specsDoc) && isset($specsDoc['levels']) && is_array($specsDoc['levels'])) {
        foreach ($specsDoc['levels'] as &$spec) {
            if (!is_array($spec)) {
                continue;
            }
            $specId = (string)($spec['id'] ?? '');
            if (isset($oldToNew[$specId])) {
                $newTier = $oldToNew[$specId]['newTier'];
                $spec['id'] = $oldToNew[$specId]['newId'];
                $spec['tier'] = $newTier;
                if (isset(TIER_WAITING_SLOT_RANGES[$newTier])) {
                    $spec['waitingSlots'] = TIER_WAITING_SLOT_RANGES[$newTier];
                }
            }
        }
        unset($spec);
        file_put_contents($specsPath, pretty_json_2($specsDoc));
    }
}

echo "Indexed $n level(s). Existing saves keyed by old level IDs will no longer match.\n";
