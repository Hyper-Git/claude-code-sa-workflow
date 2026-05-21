from diagrams import Diagram, Cluster, Edge
from diagrams.aws.compute import ECS, EC2
from diagrams.aws.database import Aurora, ElastiCache
from diagrams.aws.network import CloudFront, APIGateway, VPC, ELB
from diagrams.aws.storage import S3
from diagrams.aws.media import ElementalMedialive, ElementalMediaconvert, ElementalMediapackage
from diagrams.aws.security import KMS, WAF, GuardDuty
from diagrams.aws.management import Cloudwatch, Cloudtrail
from diagrams.aws.devtools import Codepipeline, Codebuild
from diagrams.aws.integration import SQS

graph_attr = {
    "fontsize": "14",
    "bgcolor": "white",
    "pad": "0.5",
}

with Diagram(
    "AuroraStream — Option B: Strangler-Fig Modernisation",
    filename="aurorastream-architecture",
    outformat="png",
    graph_attr=graph_attr,
    direction="LR",
    show=False,
):
    waf = WAF("AWS WAF")
    cf = CloudFront("CloudFront\n+ Origin Shield\n(ap-southeast-1)")
    waf >> cf

    with Cluster("EU West 1 — Primary (eu-west-1)"):
        alb = ELB("ALB")
        cf >> alb

        with Cluster("ECS Fargate Services (Phase 3+)"):
            ecs_auth = ECS("Auth Service")
            ecs_content = ECS("Content Catalogue")
            ecs_transcoding = ECS("Transcoding API")

        ec2 = EC2("Java Monolith\n(EC2 - Phase 1-2)")
        apigw = APIGateway("API Gateway\n(Strangler Proxy)")
        alb >> apigw
        apigw >> ec2
        apigw >> ecs_auth
        apigw >> ecs_content
        apigw >> ecs_transcoding

        sqs = SQS("SQS\n(sync queue)")
        ec2 >> sqs
        sqs >> ecs_content

        with Cluster("Data Layer"):
            aurora_primary = Aurora("Aurora PostgreSQL\nGlobal DB (Primary)")
            cache = ElastiCache("ElastiCache\nServerless")
            s3 = S3("S3 Content\nOrigin")

        ecs_auth >> aurora_primary
        ecs_content >> aurora_primary
        ecs_transcoding >> aurora_primary
        ec2 >> aurora_primary
        ec2 >> cache

        with Cluster("Media Pipeline (Phase 2+)"):
            mediaconvert = ElementalMediaconvert("MediaConvert\n(VOD)")
            medialive = ElementalMedialive("MediaLive\n(Live, dual-pipeline)")
            mediapackage = ElementalMediapackage("MediaPackage\n(ABR packaging)")

        mediaconvert >> s3
        medialive >> mediapackage
        mediapackage >> s3
        s3 >> cf

        kms = KMS("KMS CMK\n(eu-west-1 only)")
        aurora_primary >> Edge(style="dashed") >> kms
        s3 >> Edge(style="dashed") >> kms

        with Cluster("CI/CD"):
            pipeline = Codepipeline("CodePipeline")
            build = Codebuild("CodeBuild")
            pipeline >> build

        with Cluster("Observability & Compliance"):
            cw = Cloudwatch("CloudWatch\n+ X-Ray")
            ct = Cloudtrail("CloudTrail\n(org-wide)")
            gd = GuardDuty("GuardDuty")

    with Cluster("EU Central 1 — DR (eu-central-1)"):
        aurora_dr = Aurora("Aurora Global DB\nSecondary (DR)\nRPO <1s / RTO ~1min")
        s3_dr = S3("S3 Replication\n(EU-only)")

    aurora_primary >> Edge(label="EU-only replication", style="bold") >> aurora_dr
    s3 >> Edge(label="EU-only replication", style="bold") >> s3_dr
