def COLOR_MAP = [
    'SUCCESS': 'good',     // Green
    'FAILURE': 'danger',   // Red
    'UNSTABLE': 'warning', // Yellow
    'ABORTED': '#808080'   // Grey
]

pipeline {
    agent any
    tools{
        maven 'maven3.9.16'
        jdk 'jdk21'
    }
    stages {
        stage("Facth the code"){
            steps{
                git branch: 'main', url: 'https://github.com/hkhcoder/vprofile-project.git'
            }
        }
        stage('Build') {
            steps {
                sh 'mvn clean install -DskipTests'
            }
            post{
                success{
                    echo "archive the artifact"
                    archiveArtifacts artifacts: '**/*.war'
                }
            }
        }
        stage("unnit test"){
            steps{
                sh 'mvn test'
                sh 'mkdir -p versions'
                sh 'cp target/vprofile-v2.war  versions/vprofile-$BUILD_ID.war'
            }
        }

        stage("code analysis with checkstyle"){

            steps{
                sh 'mvn checkstyle:checkstyle'
            }
        }

        stage('SonarQube Scan') {
                environment {
                   SCANNER_HOME = tool 'sonar8.2'
                }
            steps {
                withSonarQubeEnv('mysonar') {
                    sh '''
                        ${SCANNER_HOME}/bin/sonar-scanner \
                        -Dsonar.projectKey=vprofile \
                        -Dsonar.projectName=vprofile \
                        -Dsonar.projectVersion=1.0 \
                        -Dsonar.sources=src/ \
                        -Dsonar.java.binaries=target/test-classes/com/visualpathit/account/controllerTest/ \
                        -Dsonar.junit.reportsPath=target/surefire-reports/ \
                        -Dsonar.jacoco.reportsPath=target/jacoco.exec \
                        -Dsonar.java.checkstyle.reportPaths=target/checkstyle-result.xml
                    '''
                }
            }
        
        }
        stage("quality gate"){
            steps{
               timeout(time: 10, unit: 'MINUTES') {
               waitForQualityGate abortPipeline: true
                       }
             }
        }
        stage('upload artifact on nexus'){
            steps{

                  nexusArtifactUploader(
                  nexusVersion: 'nexus3',
                  protocol: 'http',
                  nexusUrl: '13.233.17.130:8081',
                  groupId: 'QA',
                  version:"${env.BUILD_ID}-${env.BUILD_TIMESTAMP}",
                  repository: 'vprofile-repo',
                  credentialsId: 'nexuslogin',
                  artifacts: [
                      [artifactId: 'vproapp-v',
                       classifier: '',
                       file: 'target/vprofile-v2.war',
                       type: 'war']
                  ]
               )
            }
        }
    }
    post {
        always {
            echo 'Slack Notifications.'
            slackSend channel: '#jenkinscicd',
                color: COLOR_MAP[currentBuild.currentResult],
                message: "*${currentBuild.currentResult}:* Job ${env.JOB_NAME} build ${env.BUILD_NUMBER} \n More info at: ${env.BUILD_URL}"
        }
    }
}



/* set jenkkins environment
nexusUrl: env.NEXUS_URL,
repository: env.NEXUS_REPO,
credentialsId: 'nexuslogin',  */
