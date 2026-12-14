<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Hooks\Contracts\StoryOwnedLinksMiddleware;
use App\Http\Serializers\StorySerializer;
use App\Models\Story;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** A Story's create or update may only link the caller's own documents (OwnedLinks). */
final class StoryOwnedLinks implements StoryOwnedLinksMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        OwnedLinks::check($request, $request->isMethod('POST') ? 'create' : 'update', StorySerializer::class, Story::class);

        return $next($request);
    }
}
