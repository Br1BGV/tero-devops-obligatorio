import { Injectable, NestMiddleware } from '@nestjs/common';
import { Request, Response, NextFunction } from 'express';

@Injectable()
export class LoggerMiddleware implements NestMiddleware {
  use(request: Request, response: Response, next: NextFunction) {
    if (request.path === '/health' || request.path === '/metrics') {
      next();
      return;
    }
    const started = Date.now();
    response.on('finish', () => {
      console.log(JSON.stringify({
        time: new Date().toISOString(),
        level: 'info',
        service: 'checkout',
        message: 'request',
        method: request.method,
        path: request.path,
        status: response.statusCode,
        latency_ms: Date.now() - started,
      }));
    });
    next();
  }
}
