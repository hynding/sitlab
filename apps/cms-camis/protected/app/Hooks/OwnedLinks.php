<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Models\User;
use App\Support\StrapiApiTokens;
use App\Support\StrapiError;
use Illuminate\Http\Request;

/**
 * Story ownership's linking rule, as apps/cms-node/src/utils/ownership.ts has it: a signed-in user
 * may only link documents they own. A relation to someone else's document (or to none) is a 400
 * ValidationError `Document with id "X" not found`, before anything is written. API tokens and
 * the admin panel are not restricted. The rest of the rule (each user sees and changes only their
 * own documents, `owner` is theirs and cannot be set) is roles.json's condition and assign.
 *
 * Each owned type's create and update routes run it through a middleware of its own (camis.json).
 */
final class OwnedLinks
{
    /**
     * @param class-string $serializer the type's serializer, whose FIELDS name its relations
     * @param class-string $model the type's model
     */
    public static function check(Request $request, string $action, string $serializer, string $model): void
    {
        $user = $request->user();
        if (! $user instanceof User || StrapiApiTokens::current() !== null) {
            return;
        }
        $data = $request->input('data');
        if (! is_array($data)) {
            return;
        }
        // An update of someone else's document is the controller's 404, as the service's null is.
        if ($action === 'update') {
            $key = (string) $request->route('key');
            if (! $model::query()->where('document_id', $key)->where('owner_id', $user->getKey())->exists()) {
                return;
            }
        }
        foreach ($serializer::FIELDS as $name => $field) {
            $target = $field['model'] ?? null;
            if ($name === 'owner' || ! is_string($target) || ! array_key_exists($name, $data) || ! self::owned($target)) {
                continue;
            }
            $refs = array_values(array_unique(self::references($data[$name]), SORT_REGULAR));
            if ($refs === []) {
                continue;
            }
            $documentIds = array_values(array_filter($refs, 'is_string'));
            $ids = array_values(array_filter($refs, 'is_int'));
            $owned = $target::query()
                ->where('owner_id', $user->getKey())
                ->where(fn ($q) => $q->whereIn('document_id', $documentIds)->orWhereIn('id', $ids))
                ->get(['id', 'document_id']);
            foreach ($refs as $ref) {
                if (! $owned->contains(fn ($row) => $row->document_id === $ref || $row->id === $ref)) {
                    throw StrapiError::validation("Document with id \"{$ref}\" not found");
                }
            }
        }
    }

    /** Whether a model's documents belong to a user: its table has an owner. */
    private static function owned(string $model): bool
    {
        return in_array($model, [
            \App\Models\Story::class,
            \App\Models\Character::class,
            \App\Models\CharacterArc::class,
            \App\Models\PlotLine::class,
            \App\Models\Scene::class,
            \App\Models\Source::class,
        ], true);
    }

    /**
     * The documents a relation value links: plain values, `connect` and `set`, not `disconnect`.
     *
     * @return list<string|int>
     */
    private static function references(mixed $value): array
    {
        if ($value === null) {
            return [];
        }
        if (is_string($value)) {
            return [$value];
        }
        if (is_int($value)) {
            return [$value];
        }
        if (! is_array($value)) {
            return [];
        }
        if (array_is_list($value)) {
            return array_merge([], ...array_map(self::references(...), $value));
        }
        if (array_key_exists('connect', $value) || array_key_exists('set', $value) || array_key_exists('disconnect', $value)) {
            return [...self::references($value['connect'] ?? null), ...self::references($value['set'] ?? null)];
        }
        if (is_string($value['documentId'] ?? null)) {
            return [$value['documentId']];
        }
        if (is_int($value['id'] ?? null) || is_string($value['id'] ?? null)) {
            return [$value['id']];
        }

        return [];
    }
}
