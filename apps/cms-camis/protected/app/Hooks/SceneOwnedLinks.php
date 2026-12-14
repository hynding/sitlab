<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Hooks\Contracts\SceneOwnedLinksMiddleware;
use App\Http\Serializers\SceneSerializer;
use App\Models\Scene;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** A Scene's create or update may only link the caller's own documents (OwnedLinks). */
final class SceneOwnedLinks implements SceneOwnedLinksMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        OwnedLinks::check($request, $request->isMethod('POST') ? 'create' : 'update', SceneSerializer::class, Scene::class);

        return $next($request);
    }
}
