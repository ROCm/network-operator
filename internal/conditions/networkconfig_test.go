/*
Copyright (c) Advanced Micro Devices, Inc. All rights reserved.

Licensed under the Apache License, Version 2.0 (the \"License\");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

     http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an \"AS IS\" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

package conditions

import (
	"testing"

	amdv1alpha1 "github.com/ROCm/network-operator/api/v1alpha1"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
)

func TestUpdateReadyFromStatus(t *testing.T) {
	enabled, disabled := true, false
	ready := amdv1alpha1.DeploymentStatus{DesiredNumber: 2, AvailableNumber: 2}
	partial := amdv1alpha1.DeploymentStatus{DesiredNumber: 2, AvailableNumber: 1}
	none := amdv1alpha1.DeploymentStatus{}

	tests := []struct {
		name       string
		driver     *bool
		drivers    amdv1alpha1.DeploymentStatus
		dp         amdv1alpha1.DeploymentStatus
		wantStatus metav1.ConditionStatus
		wantReason string
	}{
		{"all ready", &enabled, ready, ready, metav1.ConditionTrue, ReadyStatus},
		{"driver building", &enabled, partial, ready, metav1.ConditionFalse, DriverNotReady},
		{"driver not scheduled yet", &enabled, none, ready, metav1.ConditionFalse, DriverNotReady},
		{"driver not managed", &disabled, none, ready, metav1.ConditionTrue, ReadyStatus},
		{"driver unset", nil, none, ready, metav1.ConditionTrue, ReadyStatus},
		{"device plugin starting", &enabled, ready, partial, metav1.ConditionFalse, DevicePluginNotReady},
		{"device plugin not scheduled", &disabled, none, none, metav1.ConditionFalse, DevicePluginNotReady},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			nc := &amdv1alpha1.NetworkConfig{}
			nc.Spec.Driver.Enable = tt.driver
			nc.Status.Drivers, nc.Status.DevicePlugin = tt.drivers, tt.dp
			UpdateReadyFromStatus(nc)
			got := findCondition(nc.Status.Conditions, ConditionTypeReady)
			if got == nil || got.Status != tt.wantStatus || got.Reason != tt.wantReason {
				t.Fatalf("got %+v, want status=%s reason=%s", got, tt.wantStatus, tt.wantReason)
			}
		})
	}
}

func TestUpdateReadyFromStatusKeepsTransitionTime(t *testing.T) {
	nc := &amdv1alpha1.NetworkConfig{}
	nc.Status.DevicePlugin = amdv1alpha1.DeploymentStatus{DesiredNumber: 1, AvailableNumber: 1}
	UpdateReadyFromStatus(nc)
	first := findCondition(nc.Status.Conditions, ConditionTypeReady).LastTransitionTime
	UpdateReadyFromStatus(nc)
	if got := findCondition(nc.Status.Conditions, ConditionTypeReady).LastTransitionTime; !got.Equal(&first) {
		t.Fatalf("LastTransitionTime changed without a status transition: %v -> %v", first, got)
	}
}
