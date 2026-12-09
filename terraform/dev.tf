# ────────────────────────────────────────────────────────────────
# Dev preview — dev.cachemeifyoucan.dev
#
# Isolated preview of the dev branch: separate CloudFront
# distribution and certificate, using the existing OAC. Content is
# served from the "dev/" prefix of the same site bucket, so the
# production root prefix and its distribution are untouched.
#
# The Route 53 alias points only at the verified dev distribution.
# ────────────────────────────────────────────────────────────────

# ── Origin Access ──
#
# Reuses the existing production OAC read-only. The portfolio profile's
# permissions boundary does not allow cloudfront:CreateOriginAccessControl,
# and sharing one OAC across multiple distributions is the documented
# pattern, so no new OAC is created.

data "aws_cloudfront_origin_access_control" "site" {
  # existing production OAC (cachemeifyoucan.dev-oac), managed in main.tf
  id = "EL0B0J96ACCI3"
}

# ── Certificate for dev.cachemeifyoucan.dev ──

resource "aws_acm_certificate" "dev" {
  domain_name       = "dev.${var.domain}"
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "dev_cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.dev.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  zone_id = aws_route53_zone.main.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = 60
  records = [each.value.record]
}

resource "aws_acm_certificate_validation" "dev" {
  certificate_arn         = aws_acm_certificate.dev.arn
  validation_record_fqdns = [for record in aws_route53_record.dev_cert_validation : record.fqdn]
}

# ── Dev distribution (serves the "dev/" prefix of the site bucket) ──

resource "aws_cloudfront_distribution" "dev" {
  enabled             = true
  comment             = "Dev preview — dev.cachemeifyoucan.dev"
  default_root_object = "index.html"
  aliases             = ["dev.${var.domain}"]
  http_version        = "http2and3"
  is_ipv6_enabled     = true
  price_class         = "PriceClass_100"

  origin {
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_id                = "s3-site-dev"
    origin_path              = "/dev"
    origin_access_control_id = data.aws_cloudfront_origin_access_control.site.id
  }

  default_cache_behavior {
    target_origin_id       = "s3-site-dev"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    min_ttl     = 0
    default_ttl = 60
    max_ttl     = 3600
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.dev.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

# ── DNS alias ──
resource "aws_route53_record" "dev" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "dev.${var.domain}"
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.dev.domain_name
    zone_id                = aws_cloudfront_distribution.dev.hosted_zone_id
    evaluate_target_health = false
  }
}

output "dev_cloudfront_domain" {
  value = aws_cloudfront_distribution.dev.domain_name
}

output "dev_distribution_id" {
  value = aws_cloudfront_distribution.dev.id
}
