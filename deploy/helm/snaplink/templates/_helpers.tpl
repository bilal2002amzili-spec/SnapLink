{{- define "snaplink.selector" -}}
app.kubernetes.io/name: snaplink
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "snaplink.labels" -}}
{{ include "snaplink.selector" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end }}

{{- define "snaplink.image" -}}
{{ .Values.image.repository }}:{{ required "image.tag est obligatoire (SHA du commit)" .Values.image.tag }}{{ with .Values.image.digest }}@{{ . }}{{ end }}
{{- end }}

{{/* Kubernetes remplace $(POSTGRES_PASSWORD) au démarrage du conteneur. */}}
{{- define "snaplink.databaseEnv" -}}
- name: POSTGRES_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ .Values.existingSecret }}
      key: postgres-password
- name: DATABASE_URL
  value: postgresql+psycopg://snaplink:$(POSTGRES_PASSWORD)@{{ .Release.Name }}-db:5432/snaplink
{{- end }}

{{- define "snaplink.podSecurity" -}}
runAsNonRoot: true
seccompProfile:
  type: RuntimeDefault
{{- end }}

{{- define "snaplink.containerSecurity" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
capabilities:
  drop: [ALL]
{{- end }}
