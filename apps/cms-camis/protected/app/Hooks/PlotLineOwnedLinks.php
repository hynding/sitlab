<?php

declare(strict_types=1);

namespace App\Hooks;

use App\Hooks\Contracts\PlotLineOwnedLinksMiddleware;
use App\Http\Serializers\PlotLineSerializer;
use App\Models\PlotLine;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** A PlotLine's create or update may only link the caller's own documents (OwnedLinks). */
final class PlotLineOwnedLinks implements PlotLineOwnedLinksMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        OwnedLinks::check($request, $request->isMethod('POST') ? 'create' : 'update', PlotLineSerializer::class, PlotLine::class);

        return $next($request);
    }
}
